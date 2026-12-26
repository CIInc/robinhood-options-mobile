import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';
import 'package:robinhood_options_mobile/widgets/macro_assessment_dashboard_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_mocks.dart';

MacroAssessment _buildAssessment({
  OfficialInflationData? officialInflation,
  double? inflationYoY,
  String economicCycle = 'Expansion',
}) {
  return MacroAssessment(
    status: 'RISK_ON',
    score: 72,
    confidence: 85,
    economicCycle: economicCycle,
    inflationYoY: inflationYoY,
    officialInflation: officialInflation,
    signalDivergence: SignalDivergence(
      bullishCount: 12,
      bearishCount: 3,
      neutralCount: 5,
      isConflicted: false,
    ),
    indicators: MacroIndicators(
      vix: MacroIndicator(value: 15.2, signal: 'BULLISH', trend: 'Falling'),
      tnx: MacroIndicator(value: 4.15, signal: 'NEUTRAL', trend: 'Stable'),
      marketTrend: MacroIndicator(
        value: 590.5,
        signal: 'BULLISH',
        trend: 'Uptrend',
      ),
      inflationExpectations: MacroIndicator(
        value: 2.32,
        signal: 'NEUTRAL',
        trend: 'Anchored',
      ),
    ),
    reason: 'Positive breadth and anchored inflation.',
    aiAnalysis: 'Mock analysis for test.',
    timestamp: DateTime(2026, 12, 15, 10, 0),
  );
}

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('OfficialInflationData & MacroAssessment', () {
    test('fromMap and toMap round-trip all series and release dates', () {
      final raw = <String, dynamic>{
        'cpiYoY': 2.74,
        'cpiMoM': 0.21,
        'cpiYoYDelta': -0.12,
        'coreCpiYoY': 3.21,
        'coreCpiMoM': 0.25,
        'corePceYoY': 2.81,
        'corePceMoM': 0.19,
        'fedFundsRate': 4.33,
        'fedFundsReleaseDate': '2026-11-01',
        'realPolicyRate': 1.52,
        'cpiReleaseDate': '2026-11-01',
        'coreCpiReleaseDate': '2026-11-01',
        'corePceReleaseDate': '2026-10-01',
        'latestReleaseDate': '2026-11-01',
        'source': 'FRED (BLS / BEA)',
        'fetchedAt': 1700000000000,
        'isFallback': false,
      };
      final parsed = OfficialInflationData.fromMap(raw);
      expect(parsed.cpiYoY, 2.74);
      expect(parsed.cpiMoM, 0.21);
      expect(parsed.directionLabel, 'Cooling ↓');
      expect(parsed.coreCpiYoY, 3.21);
      expect(parsed.corePceYoY, 2.81);
      expect(parsed.fedFundsRate, 4.33);
      expect(parsed.realPolicyRate, 1.52);
      expect(parsed.latestReleaseDate, '2026-11-01');
      expect(parsed.hasAnySeries, isTrue);

      final roundTrip = OfficialInflationData.fromMap(parsed.toMap());
      expect(roundTrip.cpiYoY, 2.74);
      expect(roundTrip.corePceYoY, 2.81);
      expect(roundTrip.fedFundsRate, 4.33);
      expect(roundTrip.realPolicyRate, 1.52);
      expect(roundTrip.source, 'FRED (BLS / BEA)');
    });

    test('effectiveInflationYoY prefers officialInflation over fallback', () {
      final withOfficial = _buildAssessment(
        inflationYoY: 2.4,
        officialInflation: OfficialInflationData(
          cpiYoY: 2.9,
          coreCpiYoY: 3.3,
          corePceYoY: 2.8,
          latestReleaseDate: '2026-11-01',
        ),
      );
      expect(withOfficial.effectiveInflationYoY, 2.9);
      expect(withOfficial.hasOfficialInflation, isTrue);

      final withoutOfficial = _buildAssessment(
        inflationYoY: 3.1,
        economicCycle: 'Late-Cycle',
      );
      expect(withoutOfficial.effectiveInflationYoY, 3.1);
      expect(withoutOfficial.hasOfficialInflation, isFalse);

      final cycleFallback = _buildAssessment(economicCycle: 'Recession Watch');
      expect(cycleFallback.effectiveInflationYoY, 1.8);
    });
  });

  group('MacroAssessmentDashboardWidget Official Inflation UI', () {
    testWidgets(
        'renders official CPI, Core CPI, Core PCE and release date cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = AgenticTradingProvider();
      provider.macroAssessmentForTesting = _buildAssessment(
        inflationYoY: 2.7,
        officialInflation: OfficialInflationData(
          cpiYoY: 2.7,
          cpiMoM: 0.2,
          cpiYoYDelta: -0.1,
          coreCpiYoY: 3.2,
          coreCpiMoM: 0.25,
          corePceYoY: 2.8,
          corePceMoM: 0.19,
          fedFundsRate: 4.33,
          realPolicyRate: 1.53,
          latestReleaseDate: '2026-11-01',
          source: 'FRED (BLS / BEA)',
        ),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AgenticTradingProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: MacroAssessmentDashboardWidget(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Rates & Inflation'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Rates & Inflation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rates & Inflation'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Official Government Inflation'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Official Government Inflation'));
      await tester.pumpAndSettle();

      expect(find.text('Official Government Inflation'), findsOneWidget);
      expect(find.text('Cooling ↓'), findsOneWidget);
      expect(
          find.text('FRED (BLS / BEA) · Release 2026-11-01'), findsOneWidget);
      expect(find.text('2.7%'), findsWidgets);
      expect(find.text('3.2%'), findsOneWidget);
      expect(find.text('2.8%'), findsOneWidget);
      expect(find.text('4.33%'), findsOneWidget);
      expect(find.text('+1.53%'), findsOneWidget);
      expect(
        find.text('Official 2.7% vs. 10Y Breakeven 2.3% (+38 bps)'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
