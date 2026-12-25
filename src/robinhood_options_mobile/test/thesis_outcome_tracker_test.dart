import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/group_analysis.dart';
import 'package:robinhood_options_mobile/services/thesis_outcome_tracker_service.dart';
import 'package:robinhood_options_mobile/widgets/thesis_outcome_tracker_card.dart';

void main() {
  final entryDate = DateTime(2026, 12, 1, 14, 0);
  final now = DateTime(2026, 12, 25, 14, 0);

  GroupAnalysisPost buildPost({
    String symbol = 'NVDA',
    GroupAnalysisSentiment sentiment = GroupAnalysisSentiment.bullish,
    double? entryReferencePrice = 100.0,
    double? spyEntryPrice = 500.0,
    double? targetPercent = 15.0,
    double? invalidationPercent = 5.0,
    GroupAnalysisTimeHorizon horizon = GroupAnalysisTimeHorizon.shortTerm,
    Map<String, dynamic>? strategyTemplateJson,
  }) {
    return GroupAnalysisPost(
      id: 'post_1',
      groupId: 'grp_1',
      authorId: 'user_1',
      authorName: 'Alex',
      title: 'Breakout thesis',
      symbol: symbol,
      sentiment: sentiment,
      thesis: 'Momentum setup with defined invalidation.',
      entryReferencePrice: entryReferencePrice,
      entryTimestamp: entryDate,
      spyEntryPrice: spyEntryPrice,
      targetPercent: targetPercent,
      invalidationPercent: invalidationPercent,
      strategyTemplateJson: strategyTemplateJson,
      timeHorizon: horizon,
      createdAt: entryDate,
    );
  }

  group('ThesisOutcomeTrackerService', () {
    test('evaluates bullish targetReached and alpha vs SPY', () {
      final result = ThesisOutcomeTrackerService.evaluate(
        post: buildPost(),
        currentPrice: 118.0,
        currentSpyPrice: 525.0,
        quoteTimestamp: now.subtract(const Duration(hours: 2)),
        now: now,
      );

      expect(result, isNotNull);
      expect(result!.status, ThesisOutcomeStatus.targetReached);
      expect(result.returnPercent, closeTo(18.0, 0.001));
      expect(result.spyReturnPercent, closeTo(5.0, 0.001));
      expect(result.alphaVsSpyPercent, closeTo(13.0, 0.001));
      expect(result.formattedReturn, '+18.0%');
      expect(result.formattedAlphaVsSpy, '+13.0% vs SPY');
      expect(result.isStaleQuote, false);
      expect(result.provenanceLabel(now: now), 'Quote 2h ago');
    });

    test('evaluates bearish directional return and invalidated status', () {
      final winningShort = ThesisOutcomeTrackerService.evaluate(
        post: buildPost(
          sentiment: GroupAnalysisSentiment.bearish,
          targetPercent: 10.0,
          invalidationPercent: 5.0,
        ),
        currentPrice: 92.0,
        currentSpyPrice: 505.0,
        quoteTimestamp: now,
        now: now,
      );
      expect(winningShort!.status, ThesisOutcomeStatus.active);
      expect(winningShort.returnPercent, closeTo(8.0, 0.001));
      expect(winningShort.alphaVsSpyPercent, closeTo(7.0, 0.001));

      final stoppedShort = ThesisOutcomeTrackerService.evaluate(
        post: buildPost(
          sentiment: GroupAnalysisSentiment.bearish,
          targetPercent: 10.0,
          invalidationPercent: 5.0,
        ),
        currentPrice: 106.0,
        currentSpyPrice: 500.0,
        quoteTimestamp: now,
        now: now,
      );
      expect(stoppedShort!.status, ThesisOutcomeStatus.invalidated);
      expect(stoppedShort.returnPercent, closeTo(-6.0, 0.001));
    });

    test('marks thesis expired past horizon and flags stale quote', () {
      final afterHorizon = entryDate.add(const Duration(days: 35));
      final result = ThesisOutcomeTrackerService.evaluate(
        post: buildPost(
          horizon: GroupAnalysisTimeHorizon.shortTerm,
          targetPercent: 20.0,
          invalidationPercent: 10.0,
        ),
        currentPrice: 105.0,
        quoteTimestamp: afterHorizon.subtract(const Duration(days: 3)),
        now: afterHorizon,
      );

      expect(result!.status, ThesisOutcomeStatus.expired);
      expect(result.isStaleQuote, true);
      expect(
          result.provenanceLabel(now: afterHorizon), contains('Stale quote'));
    });

    test('formats flat 0.0% neutrally and hides dollar symbols in semantics',
        () {
      final result = ThesisOutcomeTrackerService.evaluate(
        post: buildPost(),
        currentPrice: 100.0,
        currentSpyPrice: 500.0,
        quoteTimestamp: now,
        now: now,
      );

      expect(result!.formattedReturn, '0.0%');
      expect(result.formattedAlphaVsSpy, '0.0% vs SPY');
      final spoken = result.semanticsLabel('NVDA', now: now);
      expect(spoken, isNot(contains(r'$')));
      expect(spoken, contains('0.0%'));
      expect(spoken, contains('percentage-only'));
    });

    test('returns null on missing or non-positive reference/quote prices', () {
      expect(
        ThesisOutcomeTrackerService.evaluate(
          post: buildPost(entryReferencePrice: null),
          currentPrice: 100.0,
        ),
        isNull,
      );
      expect(
        ThesisOutcomeTrackerService.evaluate(
          post: buildPost(),
          currentPrice: 0.0,
        ),
        isNull,
      );
    });

    test(
        'GroupAnalysisPost safely parses valid and malformed strategy template',
        () {
      final validConfig = TradeStrategyConfig(
        takeProfitPercent: 15.0,
        stopLossPercent: 5.0,
      );
      final postWithTemplate = buildPost(
        strategyTemplateJson: validConfig.toJson(),
      );
      final roundTripped = GroupAnalysisPost.fromJson(
        postWithTemplate.toJson(),
        'post_1',
      );
      expect(roundTripped.entryReferencePrice, 100.0);
      expect(roundTripped.spyEntryPrice, 500.0);
      expect(roundTripped.targetPercent, 15.0);
      expect(roundTripped.invalidationPercent, 5.0);
      expect(roundTripped.strategyTemplate?.takeProfitPercent, 15.0);

      final malformed = buildPost(
        strategyTemplateJson: {'takeProfitPercent': 'not-a-number'},
      );
      expect(malformed.strategyTemplate, isNull);
    });
  });

  group('ThesisOutcomeTrackerCard', () {
    testWidgets(
        'renders %-only outcome on 320px viewport with focusable Backtest CTA',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var replayTapped = false;
      final outcome = ThesisOutcomeTrackerService.evaluate(
        post: buildPost(),
        currentPrice: 112.5,
        currentSpyPrice: 515.0,
        quoteTimestamp: now.subtract(const Duration(minutes: 45)),
        now: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: ThesisOutcomeTrackerCard(
                symbol: 'NVDA',
                outcome: outcome,
                hasStrategyTemplate: true,
                now: now,
                onTestInBacktest: () => replayTapped = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('+12.5%'), findsOneWidget);
      expect(find.text('+9.5% vs SPY'), findsOneWidget);
      expect(find.text('Quote 45m ago'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing);

      await tester.tap(find.text('Test in Backtest'));
      await tester.pumpAndSettle();
      expect(replayTapped, true);
    });
  });
}
