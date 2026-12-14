import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/services/earnings_move_analyzer.dart';
import 'package:robinhood_options_mobile/widgets/earnings_implied_move_card.dart';

void main() {
  EarningsMoveAnalysis buildAnalysis({
    required DateTime now,
    required DateTime nextEarnings,
  }) {
    final bars = [
      InstrumentHistorical(
          DateTime(2026, 7, 29), 199, 200, 201, 198, 1000, '', false),
      InstrumentHistorical(
          DateTime(2026, 7, 30), 204, 206, 207, 203, 2000, '', false),
    ];
    final rawEarnings = [
      {
        'report': {'date': '2026-07-29', 'timing': 'pm'},
        'eps': {'estimate': '1.20', 'actual': '1.35'},
      },
    ];
    return EarningsMoveAnalyzer.analyze(
      symbol: 'AAPL',
      spotPrice: 200.0,
      nextEarningsDate: nextEarnings,
      currentIv: 0.50,
      rawEarnings: rawEarnings,
      historicalBars: bars,
      simulatedNow: now,
    );
  }

  testWidgets('renders implied move, range, history, and disclaimer within 30d',
      (tester) async {
    final analysis = buildAnalysis(
      now: DateTime(2026, 10, 1),
      nextEarnings: DateTime(2026, 10, 15),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: EarningsImpliedMoveCard(analysis: analysis),
          ),
        ),
      ),
    );

    expect(find.text('Earnings Implied Move'), findsOneWidget);
    expect(find.textContaining('0.84× Implied'), findsOneWidget);
    expect(find.textContaining('Avg 1D Move (1Q)'), findsOneWidget);
    expect(find.textContaining('Hist. IV Crush'), findsOneWidget);
    expect(find.text('N/A'), findsOneWidget);
    expect(
      find.textContaining('do not guarantee future results'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides card when earnings is more than 30 days away',
      (tester) async {
    final analysis = buildAnalysis(
      now: DateTime(2026, 10, 1),
      nextEarnings: DateTime(2026, 11, 15),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EarningsImpliedMoveCard(analysis: analysis),
        ),
      ),
    );

    expect(find.text('Earnings Implied Move'), findsNothing);
  });

  testWidgets('masks dollar values when hideDollarValues is true',
      (tester) async {
    final analysis = buildAnalysis(
      now: DateTime(2026, 10, 1),
      nextEarnings: DateTime(2026, 10, 15),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EarningsImpliedMoveCard(
            analysis: analysis,
            hideDollarValues: true,
          ),
        ),
      ),
    );

    expect(find.text('•••• – ••••'), findsOneWidget);
    expect(find.text('±••••'), findsOneWidget);
  });
}
