import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/widgets/auto_trade_gate_audit_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AutoTradeGateAuditService classification & redaction', () {
    test('classifies every primary auto-trade gate reason accurately', () {
      expect(
        AutoTradeGateAuditService.classifyReason(passed: true, reason: 'ok'),
        AutoTradeGateCategory.accepted,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Strength 58.3% < 65%',
        ),
        AutoTradeGateCategory.signalStrength,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Signal action is HOLD, not BUY',
        ),
        AutoTradeGateCategory.consensus,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Blocked',
          signalMap: {'macroBlackoutActive': true},
        ),
        AutoTradeGateCategory.macroBlackout,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Blocked',
          signalMap: {'earningsBlackoutActive': true},
        ),
        AutoTradeGateCategory.earningsBlackout,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Blocked',
          signalMap: {'sectorBreadthBlocked': true},
        ),
        AutoTradeGateCategory.sectorVelocity,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Live quote deviation 4.2% exceeded 3%',
        ),
        AutoTradeGateCategory.quoteDeviation,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Daily trade limit reached (3/3)',
        ),
        AutoTradeGateCategory.cooldown,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Dropped pending BUY: position already held',
        ),
        AutoTradeGateCategory.duplicatePosition,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'RiskGuard rejected: max concentration reached',
        ),
        AutoTradeGateCategory.riskGuard,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Emergency stop is activated',
        ),
        AutoTradeGateCategory.emergencyStop,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Market closed',
        ),
        AutoTradeGateCategory.marketHours,
      );
      expect(
        AutoTradeGateAuditService.classifyReason(
          passed: false,
          reason: 'Market is closed',
        ),
        AutoTradeGateCategory.marketHours,
      );
    });

    test('redacts URLs and secret-like parameters and bounds length', () {
      final redacted = AutoTradeGateAuditService.redactReason(
        'Fetch failed https://api.broker.com/orders?access_token=abc123 '
        'secret=topsecret '
        '${'x' * 200}',
      );
      expect(redacted, isNot(contains('api.broker.com')));
      expect(redacted, isNot(contains('abc123')));
      expect(redacted, isNot(contains('topsecret')));
      expect(redacted, contains('[redacted-url]'));
      expect(redacted, contains('secret=[redacted]'));
      expect(
        redacted.length,
        lessThanOrEqualTo(AutoTradeGateAuditService.maxReasonLength),
      );
    });
  });

  group('AutoTradeGateAuditService summarize & persistence', () {
    test('filters by window, category, and symbol query', () {
      final now = DateTime.utc(2026, 12, 30, 18, 0);
      final decisions = [
        AutoTradeGateDecision(
          symbol: 'NVDA',
          timestamp: now.subtract(const Duration(hours: 2)),
          trigger: 'foreground',
          category: AutoTradeGateCategory.sectorVelocity,
          passed: false,
          reason: 'Weak XLK breadth',
        ),
        AutoTradeGateDecision(
          symbol: 'AAPL',
          timestamp: now.subtract(const Duration(days: 3)),
          trigger: 'background',
          category: AutoTradeGateCategory.signalStrength,
          passed: false,
          reason: 'Strength 52% < 65%',
        ),
        AutoTradeGateDecision(
          symbol: 'SPY',
          timestamp: now.subtract(const Duration(hours: 1)),
          trigger: 'foreground',
          category: AutoTradeGateCategory.accepted,
          passed: true,
          reason: 'Passed',
        ),
      ];

      final last24h = AutoTradeGateAuditService.summarize(
        decisions,
        window: AutoTradeAuditWindow.last24h,
        now: now,
      );
      expect(last24h.totalEvaluated, 2);
      expect(last24h.blockedCount, 1);
      expect(last24h.passedCount, 1);
      expect(last24h.topBlocker, AutoTradeGateCategory.sectorVelocity);

      final filtered = AutoTradeGateAuditService.summarize(
        decisions,
        window: AutoTradeAuditWindow.all,
        categoryFilter: AutoTradeGateCategory.signalStrength,
        symbolQuery: 'aap',
        now: now,
      );
      expect(filtered.decisions.length, 1);
      expect(filtered.decisions.first.symbol, 'AAPL');
    });

    test('persists round-trip and caps stored entries at maxEntries', () async {
      final now = DateTime.utc(2026, 12, 30, 18, 0);
      final batch = List.generate(
        AutoTradeGateAuditService.maxEntries + 15,
        (i) => AutoTradeGateDecision(
          symbol: 'SYM$i',
          timestamp: now.subtract(Duration(minutes: i)),
          trigger: 'foreground',
          category: AutoTradeGateCategory.signalStrength,
          passed: false,
          reason: 'Reason $i',
        ),
      );

      await AutoTradeGateAuditService.recordBatch(batch);
      final loaded = await AutoTradeGateAuditService.load();

      expect(loaded.length, AutoTradeGateAuditService.maxEntries);
      expect(loaded.first.symbol, 'SYM0');
      expect(
        loaded.last.symbol,
        'SYM${AutoTradeGateAuditService.maxEntries - 1}',
      );

      await AutoTradeGateAuditService.clear();
      expect(await AutoTradeGateAuditService.load(), isEmpty);
    });

    test('collapses consecutive identical decisions and upgrades legacy other',
        () {
      final now = DateTime.utc(2026, 12, 30, 19, 0);
      final upgraded = AutoTradeGateDecision.fromJson({
        'symbol': 'CYCLE',
        'timestamp': now.toIso8601String(),
        'trigger': 'foreground',
        'category': 'other',
        'passed': false,
        'reason': 'Market is closed',
      });
      expect(upgraded, isNotNull);
      expect(upgraded!.category, AutoTradeGateCategory.marketHours);

      final decisions = [
        AutoTradeGateDecision(
          symbol: 'CYCLE',
          timestamp: now,
          trigger: 'manual',
          category: AutoTradeGateCategory.marketHours,
          passed: false,
          reason: 'Market is closed (8:45 PM ET · After-Hours ends 8:00 PM ET)',
          isPaperMode: true,
        ),
        AutoTradeGateDecision(
          symbol: 'CYCLE',
          timestamp: now.subtract(const Duration(minutes: 6)),
          trigger: 'manual',
          category: AutoTradeGateCategory.marketHours,
          passed: false,
          reason: 'Market is closed (8:39 PM ET · After-Hours ends 8:00 PM ET)',
          isPaperMode: true,
        ),
        AutoTradeGateDecision(
          symbol: 'NVDA',
          timestamp: now.subtract(const Duration(minutes: 5)),
          trigger: 'foreground',
          category: AutoTradeGateCategory.quoteDeviation,
          passed: false,
          reason: 'Live quote deviated',
          isPaperMode: false,
        ),
        upgraded, // legacy null isPaperMode remains visible in both modes
      ];

      final paperSummary = AutoTradeGateAuditService.summarize(
        decisions,
        window: AutoTradeAuditWindow.last7d,
        paperModeFilter: true,
        now: now,
      );
      expect(paperSummary.totalEvaluated, 3);
      expect(paperSummary.groupedDecisions.length, 1);
      expect(paperSummary.groupedDecisions.first.count, 3);
      expect(paperSummary.groupedDecisions.first.latest.trigger, 'manual');
    });
  });

  group('Market-closed ET session formatting', () {
    test('formats EST and EDT timestamps with matching session cutoffs', () {
      // Dec 31, 2026 01:39 UTC = Dec 30, 2026 8:39 PM EST (UTC-5)
      final estAfterHours = AgenticTradingProvider.formatMarketClosedReason(
        instant: DateTime.utc(2026, 12, 31, 1, 39),
        allowPreMarket: false,
        allowAfterHours: true,
      );
      expect(
        estAfterHours,
        'Market is closed (8:39 PM ET · After-Hours ends 8:00 PM ET)',
      );

      // Jul 15, 2026 12:15 UTC = Jul 15, 2026 8:15 AM EDT (UTC-4)
      final edtPreMarket = AgenticTradingProvider.formatMarketClosedReason(
        instant: DateTime.utc(2026, 7, 15, 12, 15),
        allowPreMarket: true,
        allowAfterHours: false,
      );
      expect(
        edtPreMarket,
        'Market is closed (8:15 AM ET · Pre-Market 4:00–9:30 AM ET)',
      );

      final regularOnly = AgenticTradingProvider.formatMarketClosedReason(
        instant: DateTime.utc(2026, 7, 15, 21, 5),
        allowPreMarket: false,
        allowAfterHours: false,
      );
      expect(
        regularOnly,
        'Market is closed (5:05 PM ET · Regular session 9:30 AM–4:00 PM ET)',
      );
    });
  });

  group('AutoTradeGateAuditTab widget', () {
    testWidgets('renders inline, collapses duplicates, and filters at 320px',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AutoTradeGateCategory? adjusted;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutoTradeGateAuditTab(
              onAdjustGate: (cat) => adjusted = cat,
              decisions: [
                AutoTradeGateDecision(
                  symbol: 'CYCLE',
                  timestamp: DateTime.now().toUtc(),
                  trigger: 'foreground',
                  category: AutoTradeGateCategory.marketHours,
                  passed: false,
                  reason: 'Market is closed',
                ),
                AutoTradeGateDecision(
                  symbol: 'CYCLE',
                  timestamp: DateTime.now()
                      .toUtc()
                      .subtract(const Duration(minutes: 2)),
                  trigger: 'foreground',
                  category: AutoTradeGateCategory.marketHours,
                  passed: false,
                  reason: 'Market is closed',
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text("Why Didn't It Trade?"), findsOneWidget);
      expect(find.text('Market is closed'), findsOneWidget);
      expect(find.text('CYCLE'), findsOneWidget);
      expect(find.text('2×'), findsOneWidget);
      expect(find.text('Adjust Hours'), findsOneWidget);

      await tester.tap(find.byKey(const Key('adjust_top_gate_chip')));
      expect(adjusted, AutoTradeGateCategory.marketHours);
      expect(tester.takeException(), isNull);
    });

    testWidgets('applies initialSymbolFilter and shows all-passed message',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AutoTradeGateAuditTab(
              initialSymbolFilter: 'nvda',
              decisions: [
                AutoTradeGateDecision(
                  symbol: 'NVDA',
                  timestamp: DateTime.now().toUtc(),
                  trigger: 'foreground',
                  category: AutoTradeGateCategory.accepted,
                  passed: true,
                  reason: 'Passed all enabled entry gates',
                ),
                AutoTradeGateDecision(
                  symbol: 'AAPL',
                  timestamp: DateTime.now().toUtc(),
                  trigger: 'foreground',
                  category: AutoTradeGateCategory.accepted,
                  passed: true,
                  reason: 'Passed all enabled entry gates',
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        find.text('All evaluated signals passed pre-trade entry gates.'),
        findsOneWidget,
      );
      expect(find.text('AAPL'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
