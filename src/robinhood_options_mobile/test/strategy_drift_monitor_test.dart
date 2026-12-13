import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/services/strategy_drift_monitor_service.dart';

class _FakeFirebaseAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

List<Map<String, dynamic>> _buildTrades({
  required int wins,
  required int losses,
  double winAmount = 150.0,
  double lossAmount = -80.0,
  bool paperMode = true,
}) {
  final list = <Map<String, dynamic>>[];
  final start = DateTime(2026, 12, 1);
  for (int i = 0; i < wins + losses; i++) {
    final isWin = i < wins;
    list.add({
      'timestamp': start.add(Duration(hours: i)).toIso8601String(),
      'symbol': 'AAPL',
      'paperMode': paperMode,
      'profitLoss': isWin ? winAmount : lossAmount,
      'slippageBps': 2.5,
    });
  }
  return list;
}

void main() {
  group('StrategyDriftMonitorService (#337)', () {
    test(
        'evaluatePromotionReadiness passes when >=25 trades, PF>=1.35, WR>=50%, DD<=10%',
        () {
      final history = _buildTrades(wins: 16, losses: 10); // 26 trades, 61.5% WR
      final report = StrategyDriftMonitorService.evaluatePromotionReadiness(
        history,
      );
      expect(report.isReady, isTrue);
      expect(report.passedCount, 4);
      expect(report.metrics.completedTrades, 26);
      expect(report.metrics.profitFactor, greaterThan(1.35));
      expect(report.metrics.winRatePercent, greaterThan(50.0));
      expect(report.metrics.maxDrawdownPercent, lessThanOrEqualTo(10.0));
    });

    test('evaluatePromotionReadiness fails when <25 trades or PF < 1.35', () {
      final tooFew = _buildTrades(wins: 10, losses: 2);
      final r1 = StrategyDriftMonitorService.evaluatePromotionReadiness(tooFew);
      expect(r1.isReady, isFalse);
      expect(r1.hasMinTrades, isFalse);

      final lowPf = _buildTrades(
        wins: 14,
        losses: 12,
        winAmount: 100.0,
        lossAmount: -110.0,
      );
      final r2 = StrategyDriftMonitorService.evaluatePromotionReadiness(lowPf);
      expect(r2.isReady, isFalse);
      expect(r2.hasMinProfitFactor, isFalse);
    });

    test('evaluateDrift detects >2 sigma win-rate degradation', () {
      const baseline = DriftBaselineMetrics(
        label: 'Momentum Breakout',
        winRatePercent: 65.0,
        profitFactor: 1.80,
        maxDrawdownPercent: 6.0,
      );
      final badLive = _buildTrades(
        wins: 2,
        losses: 18,
        winAmount: 100.0,
        lossAmount: -100.0,
        paperMode: false,
      );
      final realized = StrategyDriftMonitorService.computeRealizedMetrics(
        badLive,
        paperMode: false,
      );
      final drift = StrategyDriftMonitorService.evaluateDrift(
        realized,
        baseline,
      );
      expect(drift.isDrifting, isTrue);
      expect(drift.winRateZScore, lessThanOrEqualTo(-2.0));
      expect(drift.statusLabel, 'Drift Detected (>2σ)');
    });
  });

  group('AgenticTradingConfig & Provider Auto-Demote (#337)', () {
    test('AgenticTradingConfig serializes autoDemoteToPaperOnDrift', () {
      final config = AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        autoDemoteToPaperOnDrift: true,
      );
      final roundtrip = AgenticTradingConfig.fromJson(config.toJson());
      expect(roundtrip.autoDemoteToPaperOnDrift, isTrue);
    });

    test(
        'evaluateDriftAndAutoDemote reverts Live mode to Paper on >2 sigma drift',
        () async {
      final provider = AgenticTradingProvider(
        analytics: _FakeFirebaseAnalytics(),
      );
      provider.loadConfigFromUser(
        AgenticTradingConfig(
          strategyConfig: TradeStrategyConfig(),
          paperTradingMode: false,
          autoTradeEnabled: true,
          autoDemoteToPaperOnDrift: true,
        ),
      );
      provider.autoTradeHistory.addAll(
        _buildTrades(
          wins: 1,
          losses: 19,
          winAmount: 100.0,
          lossAmount: -100.0,
          paperMode: false,
        ),
      );
      const baseline = DriftBaselineMetrics(
        label: 'Conservative Core',
        winRatePercent: 65.0,
        profitFactor: 1.80,
        maxDrawdownPercent: 5.0,
      );

      final report = await provider.evaluateDriftAndAutoDemote(
        baseline: baseline,
      );
      expect(report?.isDrifting, isTrue);
      expect(provider.config.paperTradingMode, isTrue);
    });
  });
}
