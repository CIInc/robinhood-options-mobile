import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/widgets/agentic_trading_performance_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/trade_execution_detail_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_mocks.dart';

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TradeExecutionDetailSheet & Cycle Diagnostics Consolidation', () {
    testWidgets(
        'TradeExecutionDetailSheet renders trade metrics and triggers onViewHistory',
        (tester) async {
      var viewHistoryTapped = false;
      final trade = <String, dynamic>{
        'symbol': 'AAPL',
        'action': 'BUY',
        'quantity': 5,
        'price': 210.50,
        'paperMode': true,
        'timestamp': DateTime(2026, 11, 30, 10, 30).millisecondsSinceEpoch,
        'reason': 'Momentum breakout alignment',
        'proposal': {
          'multiIndicatorResult': {
            'signalStrength': 85,
            'indicators': {
              'macd': {'signal': 'BUY'},
              'momentum': {'signal': 'BUY'},
            },
          },
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => TradeExecutionDetailSheet.show(
                    context,
                    trade: trade,
                    onViewHistory: () => viewHistoryTapped = true,
                  ),
                  child: const Text('Open Detail'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Detail'));
      await tester.pumpAndSettle();

      expect(find.text('AAPL'), findsOneWidget);
      expect(find.text('BUY'), findsOneWidget);
      expect(find.text('PAPER'), findsOneWidget);

      final sheetScrollable = find.descendant(
        of: find.byType(TradeExecutionDetailSheet),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('85'),
        200,
        scrollable: sheetScrollable,
      );
      expect(find.text('85'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('MACD'),
        200,
        scrollable: sheetScrollable,
      );
      expect(find.text('MACD'), findsOneWidget);

      final historyBtn =
          find.byKey(const ValueKey('trade-detail-view-history-btn'));
      await tester.scrollUntilVisible(
        historyBtn,
        200,
        scrollable: sheetScrollable,
      );
      await tester.tap(historyBtn);
      await tester.pumpAndSettle();

      expect(viewHistoryTapped, isTrue);
    });

    testWidgets(
        'Performance History tab surfaces Latest Cycle Diagnostics card',
        (tester) async {
      final provider = AgenticTradingProvider();
      provider.updateLastAutoTradeResult({
        'success': false,
        'message': 'No BUY signals met confidence threshold.',
        'timestamp': DateTime.now().toIso8601String(),
        'processedSignals': [
          {
            'symbol': 'TSLA',
            'processedStatus': 'Rejected',
            'rejectionReason': 'Signal strength 55 < 70 threshold',
            'currentPrice': 310.0,
          },
        ],
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AgenticTradingProvider>.value(
                value: provider),
            ChangeNotifierProvider<PaperTradingStore>(
              create: (_) =>
                  PaperTradingStore(firestore: FakeFirebaseFirestore()),
            ),
          ],
          child: const MaterialApp(
            home: AgenticTradingPerformanceWidget(
              initialTabIndex: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final diagCard =
          find.byKey(const ValueKey('history-latest-cycle-diagnostics-card'));
      expect(diagCard, findsOneWidget);
      expect(find.text('Latest Cycle Diagnostics'), findsOneWidget);
      expect(find.text('No Action'), findsOneWidget);

      await tester.tap(find.text('Latest Cycle Diagnostics'));
      await tester.pumpAndSettle();
      expect(find.textContaining('TSLA'), findsOneWidget);
      expect(find.text('Signal strength 55 < 70 threshold'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });

    testWidgets(
        'Stats tab renders Performance Summary hero card, respects balance masking, and formats indicators on 320px viewport',
        (tester) async {
      final provider = AgenticTradingProvider();
      provider.autoTradeHistory.add({
        'symbol': 'NVDA',
        'action': 'SELL',
        'quantity': 10,
        'price': 140.0,
        'profitLoss': 250.0,
        'paperMode': true,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'enabledIndicators': ['chaikinMoneyFlow', 'macd'],
      });
      final accountStore = AccountStore();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AgenticTradingProvider>.value(
                value: provider),
            ChangeNotifierProvider<AccountStore>.value(value: accountStore),
            ChangeNotifierProvider<PaperTradingStore>(
              create: (_) =>
                  PaperTradingStore(firestore: FakeFirebaseFirestore()),
            ),
          ],
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: Size(320, 800)),
              child: AgenticTradingPerformanceWidget(
                initialTabIndex: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(
        find.byKey(const ValueKey('performance-summary-hero-card')),
        findsOneWidget,
      );
      expect(find.text('Performance Summary'), findsOneWidget);
      expect(find.text('+\$250.00'), findsNWidgets(2));

      // Verify in-app documentation (i) button opens Performance Summary help dialog
      await tester.tap(find.byKey(const ValueKey('perf-summary-info-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Net Realized P&L & Avg'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();

      // Verify indicator combo formats chaikinMoneyFlow cleanly
      final statsListScrollable = find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Performance by Indicator Combo'),
        250,
        scrollable: statsListScrollable,
      );
      expect(find.textContaining('Chaikin Money Flow + MACD'), findsOneWidget);
      expect(find.text('100.0%'), findsWidgets);

      // Verify balance masking hides dollar amounts
      accountStore.toggleShowBalances();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AgenticTradingProvider>.value(
                value: provider),
            ChangeNotifierProvider<AccountStore>.value(value: accountStore),
            ChangeNotifierProvider<PaperTradingStore>(
              create: (_) =>
                  PaperTradingStore(firestore: FakeFirebaseFirestore()),
            ),
          ],
          child: const MaterialApp(
            home: AgenticTradingPerformanceWidget(
              initialTabIndex: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('••••'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });

    testWidgets(
        'Latest Cycle Diagnostics shows Market Closed and timeframe chips filter trades',
        (tester) async {
      final provider = AgenticTradingProvider();
      provider.updateLastAutoTradeResult({
        'success': false,
        'message': 'Auto-trade conditions not met: Market is closed',
        'timestamp': DateTime.now().toIso8601String(),
      });
      provider.autoTradeHistory.addAll([
        {
          'symbol': 'AAPL',
          'action': 'SELL',
          'quantity': 5,
          'exitPrice': 210.0,
          'profitLoss': 100.0,
          'paperMode': true,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        },
        {
          'symbol': 'MSFT',
          'action': 'SELL',
          'quantity': 5,
          'exitPrice': 400.0,
          'profitLoss': 200.0,
          'paperMode': true,
          'timestamp': DateTime.now()
              .subtract(const Duration(days: 45))
              .millisecondsSinceEpoch,
        },
      ]);

      await tester.pumpWidget(
        ChangeNotifierProvider<AgenticTradingProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: AgenticTradingPerformanceWidget(
              initialTabIndex: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Market Closed'), findsOneWidget);
      expect(find.text('Failed'), findsNothing);
      expect(find.text('AAPL'), findsOneWidget);
      expect(find.text('MSFT'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('perf-timeframe-today')));
      await tester.pumpAndSettle();

      expect(find.text('AAPL'), findsOneWidget);
      expect(find.text('MSFT'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });
  });
}
