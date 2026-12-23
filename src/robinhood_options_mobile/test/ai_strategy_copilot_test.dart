import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/mini_backtest_service.dart';
import 'package:robinhood_options_mobile/widgets/ai_strategy_copilot_sheet.dart';

void main() {
  group('TradeStrategyConfig.fromCopilotJson & RiskGuard clamping', () {
    test('parses valid patch fields and ignores unknown or invalid types', () {
      final base = TradeStrategyConfig(
        stopLossPercent: 5.0,
        takeProfitPercent: 10.0,
        tradeQuantity: 5,
        enableDynamicPositionSizing: false,
      );

      final result = TradeStrategyConfig.fromCopilotJson(
        {
          'stopLossPercent': 3.0,
          'takeProfitPercent': 9.0,
          'trailingStopEnabled': true,
          'trailingStopPercent': 2.5,
          'interval': '1h',
          'unknownField': 'ignored',
          'minSignalStrength': 'not-a-number',
          'enabledIndicators': {
            'momentum': true,
            'marketDirection': true,
            'unknownIndicator': true,
            'roc': 'bad-bool',
          },
        },
        base: base,
      );

      expect(result.config.stopLossPercent, 3.0);
      expect(result.config.takeProfitPercent, 9.0);
      expect(result.config.trailingStopEnabled, isTrue);
      expect(result.config.trailingStopPercent, 2.5);
      expect(result.config.interval, '1h');
      expect(result.config.enabledIndicators['momentum'], isTrue);
      expect(result.config.enabledIndicators['marketDirection'], isTrue);
      expect(result.config.enabledIndicators.containsKey('unknownIndicator'),
          isFalse);
      expect(result.config.minSignalStrength, base.minSignalStrength);
      expect(result.clampWarnings, isEmpty);
    });

    test('clamps unsafe stop-loss, concentration, single-stock, and SMA bounds',
        () {
      final base = TradeStrategyConfig(
        stopLossPercent: 5.0,
        maxPortfolioConcentration: 0.2,
        totalCapitalBudgetPercent: 0.5,
        maxPositionSize: 100,
        dailyTradeLimit: 5,
        enableCatastrophicStop: false,
      );

      final zeroStop = TradeStrategyConfig.fromCopilotJson(
        {
          'stopLossPercent': 0.0,
          'takeProfitPercent': 250.0,
          'maxPortfolioConcentration': 0.95,
          'maxPositionSize': 99999,
          'dailyTradeLimit': 500,
          'smaPeriodFast': 50,
          'smaPeriodSlow': 20,
          'riskPerTrade': 0.25,
        },
        base: base,
      );

      expect(zeroStop.config.stopLossPercent,
          StrategyRiskGuardLimits.minStopLossPercent);
      expect(zeroStop.config.takeProfitPercent,
          StrategyRiskGuardLimits.maxTakeProfitPercent);
      expect(zeroStop.config.maxPortfolioConcentration,
          StrategyRiskGuardLimits.maxPortfolioConcentrationCap);
      expect(zeroStop.config.maxPositionSize,
          StrategyRiskGuardLimits.maxPositionSizeCap);
      expect(zeroStop.config.dailyTradeLimit,
          StrategyRiskGuardLimits.maxDailyTradeLimit);
      expect(zeroStop.config.smaPeriodSlow,
          greaterThan(zeroStop.config.smaPeriodFast));
      expect(zeroStop.config.riskPerTrade,
          StrategyRiskGuardLimits.maxRiskPerTrade);
      expect(zeroStop.clampWarnings, isNotEmpty);

      final hugeStop = TradeStrategyConfig.fromCopilotJson(
        {'stopLossPercent': 60.0},
        base: base,
      );
      expect(hugeStop.config.stopLossPercent,
          StrategyRiskGuardLimits.maxStopLossPercent);
      expect(hugeStop.config.enableCatastrophicStop, isTrue);
    });

    test('preserves authoritative tradeQuantity when dynamic sizing is false',
        () {
      final base = TradeStrategyConfig(
        tradeQuantity: 7,
        enableDynamicPositionSizing: false,
        positionSizingMode: PositionSizingMode.fixedShares,
      );

      final result = TradeStrategyConfig.fromCopilotJson(
        {'tradeQuantity': 42, 'stopLossPercent': 4.0},
        base: base,
      );

      expect(result.config.enableDynamicPositionSizing, isFalse);
      expect(result.config.tradeQuantity, 7);
      expect(
        result.clampWarnings.any((w) => w.contains('authoritative sizing')),
        isTrue,
      );
    });
  });

  group('GenerativeService.parseStrategyCopilotResponse', () {
    test('parses structured Cloud Function response map', () {
      final base = TradeStrategyConfig(stopLossPercent: 5.0);
      final parsed = GenerativeService.parseStrategyCopilotResponse(
        {
          'strategyConfig': {
            'stopLossPercent': 3.5,
            'takeProfitPercent': 12.0,
            'macroRiskOffPolicy': 'reduceSize',
          },
          'rationale': 'Tighter stop for swing control.',
          'warnings': ['Test on paper before live.'],
          'modelVersion': 'gemini-3.1-flash-lite',
        },
        currentConfig: base,
      );

      expect(parsed.config.stopLossPercent, 3.5);
      expect(parsed.config.takeProfitPercent, 12.0);
      expect(parsed.config.macroRiskOffPolicy, MacroRiskOffPolicy.reduceSize);
      expect(parsed.rationale, 'Tighter stop for swing control.');
      expect(parsed.warnings, ['Test on paper before live.']);
      expect(parsed.modelVersion, 'gemini-3.1-flash-lite');
    });

    test('parses fenced JSON string wrapped in candidates envelope', () {
      final base = TradeStrategyConfig(stopLossPercent: 5.0);
      final parsed = GenerativeService.parseStrategyCopilotResponse(
        {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text':
                        '```json\n{"strategyConfig":{"stopLossPercent":0},"rationale":"Unsafe test"}\n```'
                  }
                ]
              }
            }
          ]
        },
        currentConfig: base,
      );

      expect(parsed.config.stopLossPercent,
          StrategyRiskGuardLimits.minStopLossPercent);
      expect(parsed.hasClamps, isTrue);
    });
  });

  group('MiniBacktestService', () {
    test('computes deterministic 60-day metrics with valid bounds', () {
      final config = TradeStrategyConfig(
        enabledIndicators: const {
          'momentum': true,
          'marketDirection': true,
        },
        minSignalStrength: 50.0,
        stopLossPercent: 3.0,
        takeProfitPercent: 8.0,
        tradeQuantity: 5,
      );

      final m1 = MiniBacktestService.runMiniBacktest(config);
      final m2 = MiniBacktestService.runMiniBacktest(config);

      expect(m1.barsEvaluated, 60);
      expect(m1.numberOfTrades, m2.numberOfTrades);
      expect(m1.winRatePercent, m2.winRatePercent);
      expect(m1.profitFactor, m2.profitFactor);
      expect(m1.maxDrawdownPercent, m2.maxDrawdownPercent);
      expect(m1.winRatePercent, inInclusiveRange(0.0, 100.0));
      expect(m1.maxDrawdownPercent, inInclusiveRange(0.0, 100.0));
      expect(m1.profitFactor, greaterThanOrEqualTo(0.0));
      expect(m1.semanticsSummary, contains('Win rate'));
      expect(m1.semanticsSummary, contains('Profit factor'));
      expect(m1.semanticsSummary, contains('Max drawdown'));
    });

    test('handles empty bar lists gracefully', () {
      final config = TradeStrategyConfig();
      final m = MiniBacktestService.runMiniBacktest(config, bars: const []);
      expect(m.numberOfTrades, 0);
      expect(m.winRatePercent, 0.0);
      expect(m.profitFactor, 0.0);
      expect(m.maxDrawdownPercent, 0.0);
      expect(m.formattedProfitFactor, '—');
    });
  });

  group('AiStrategyCopilotSheet widget tests', () {
    testWidgets(
        'generates clamped diff, displays mini-backtest score card, and applies on narrow 320px screen',
        (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      TradeStrategyConfig? applied;
      final base = TradeStrategyConfig(
        stopLossPercent: 6.0,
        takeProfitPercent: 12.0,
        tradeQuantity: 5,
        enableDynamicPositionSizing: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AiStrategyCopilotSheet(
              currentConfig: base,
              onApply: (config) => applied = config,
              generator: ({required prompt, required currentConfig}) async {
                return StrategyCopilotResult(
                  config: currentConfig.copyWith(
                    stopLossPercent: 0.0, // Intentionally unsafe -> clamped
                    takeProfitPercent: 9.0,
                    trailingStopEnabled: true,
                    tradeQuantity: 50, // Should preserve baseline 5
                  ),
                  rationale: 'Balanced swing with tighter risk controls.',
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Tap a guided prompt starter chip.
      await tester.tap(find.text('Conservative swing with tight 3% stops'));
      await tester.pump();

      // Trigger generation.
      await tester.tap(find.byKey(const Key('ai_strategy_generate_button')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Verify RiskGuard clamp banner, score card, and diff card render.
      expect(
          find.byKey(const Key('ai_strategy_clamps_banner')), findsOneWidget);
      expect(find.byKey(const Key('mini_backtest_score_card')), findsOneWidget);
      expect(find.byKey(const Key('ai_strategy_diff_card')), findsOneWidget);
      expect(find.text('Win Rate'), findsOneWidget);
      expect(find.text('Profit Factor'), findsOneWidget);
      expect(find.text('Max Drawdown'), findsOneWidget);
      expect(find.text('Trades'), findsOneWidget);

      // Tap Apply and verify clamped + authoritative sizing preserved.
      await tester
          .ensureVisible(find.byKey(const Key('ai_strategy_apply_button')));
      await tester.tap(find.byKey(const Key('ai_strategy_apply_button')));
      await tester.pumpAndSettle();

      expect(applied, isNotNull);
      expect(
          applied!.stopLossPercent, StrategyRiskGuardLimits.minStopLossPercent);
      expect(applied!.takeProfitPercent, 9.0);
      expect(applied!.trailingStopEnabled, isTrue);
      expect(applied!.tradeQuantity, 5);
    });
  });
}
