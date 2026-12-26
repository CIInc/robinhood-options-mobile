import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';
import 'package:robinhood_options_mobile/widgets/macro/expandable_markdown_analysis.dart';
import 'package:robinhood_options_mobile/widgets/macro/official_inflation_card.dart';
import 'package:robinhood_options_mobile/widgets/macro/pillar_indicators_section.dart';

void main() {
  group('PillarIndicatorsSection', () {
    testWidgets(
        'excludes supplementary inflation anchor from counts and expands on jump',
        (tester) async {
      final key = GlobalKey<PillarIndicatorsSectionState>();
      final entries = [
        const PillarIndicatorEntry(
          group: PillarGroup.volatilityPositioning,
          signal: 'BULLISH',
          child: Text('VIX Card'),
        ),
        const PillarIndicatorEntry(
          group: PillarGroup.ratesInflation,
          signal: 'NEUTRAL',
          isInflation: true,
          child: Text('TIP Card'),
        ),
        const PillarIndicatorEntry(
          group: PillarGroup.ratesInflation,
          signal: 'NEUTRAL',
          isInflation: true,
          isInflationAnchor: true,
          child: Text('Official Inflation Card'),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PillarIndicatorsSection(key: key, entries: entries),
            ),
          ),
        ),
      );

      // Anchor card is excluded from All (2) and Rates & Inflation (1 item).
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Bullish (1)'), findsOneWidget);
      expect(find.text('Neutral (1)'), findsOneWidget);
      expect(find.text('Bearish (0)'), findsOneWidget);
      expect(find.text('1 items · 0 bull · 0 bear'), findsOneWidget);

      // Programmatic jump expands Rates & Inflation.
      key.currentState!.expandAndScrollToInflation();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Official Inflation Card'), findsOneWidget);

      // Selecting Bullish filters down to VIX Card only.
      await tester.tap(find.text('Bullish (1)'));
      await tester.pumpAndSettle();
      expect(find.text('VIX Card'), findsOneWidget);
      expect(find.text('Official Inflation Card'), findsNothing);
    });
  });

  group('ExpandableMarkdownAnalysis', () {
    testWidgets('toggles between preview and full analysis for long text',
        (tester) async {
      final longText =
          List.filled(20, 'Macro liquidity remains mixed.').join(' ');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExpandableMarkdownAnalysis(markdown: longText),
          ),
        ),
      );

      expect(find.text('Read full analysis'), findsOneWidget);

      await tester.tap(find.text('Read full analysis'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
    });

    testWidgets('does not show toggle for short analysis', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ExpandableMarkdownAnalysis(markdown: 'Short macro update.'),
          ),
        ),
      );

      expect(find.text('Short macro update.'), findsOneWidget);
      expect(find.text('Read full analysis'), findsNothing);
    });
  });

  group('OfficialInflationCard T10YIE breakeven', () {
    testWidgets('prefers FRED T10YIE over TIP ETF price for spread comparison',
        (tester) async {
      final data = OfficialInflationData(
        cpiYoY: 3.1,
        coreCpiYoY: 3.0,
        corePceYoY: 2.8,
        tipsBreakeven10Y: 2.4,
        latestReleaseDate: '2026-12-01',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OfficialInflationCard(
              data: data,
              tipsBreakeven: 104.12, // TIP ETF price should be ignored
            ),
          ),
        ),
      );

      expect(
        find.text('Official 3.1% vs. 10Y Breakeven 2.4% (+70 bps)'),
        findsOneWidget,
      );
    });
  });
}
