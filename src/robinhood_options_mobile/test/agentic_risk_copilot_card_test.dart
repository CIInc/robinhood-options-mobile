import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/delta_neutral_model.dart';
import 'package:robinhood_options_mobile/model/risk_copilot_model.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/agentic_risk_copilot_card.dart';
import 'package:robinhood_options_mobile/widgets/risk_copilot_widget.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

void main() {
  group('AgenticRiskCopilotCard Accessibility & Semantics', () {
    testWidgets('renders unified semantics for score, metrics, and mitigation',
        (tester) async {
      final precomputedReport = RiskCopilotReport(
        generatedAt: DateTime.now(),
        overallScore: 82.0,
        overallSeverity: RiskCopilotSeverity.normal,
        statusHeadline: 'Hedges active · Tail risk balanced',
        summary: 'All positions monitored',
        totalOvernightGapExposure: 1250.0,
        earningsHazards: const [],
        deltaHedges: const [],
        topMitigations: const [
          RiskCopilotMitigationAction(
            id: 'mitigation_1',
            symbol: 'ES',
            title: 'Hedge delta divergence with micro futures',
            description: 'Portfolio delta exceeds desired neutral band.',
            severity: RiskCopilotSeverity.normal,
            actionLabel: 'Hedge Delta',
            targetRoute: 'delta_neutral',
          ),
        ],
        portfolioNetDelta: 14.5,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AgenticRiskCopilotCard(
                positions: const [],
                optionPositions: const [],
                precomputedReport: precomputedReport,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify title & headline
      expect(find.text('Autonomous Risk Copilot'), findsOneWidget);

      // Verify unified semantics label for risk score
      expect(
        find.bySemanticsLabel('Risk score: 82 out of 100, Normal'),
        findsOneWidget,
      );

      // Verify unified semantics labels for the 3 metric pills
      expect(
        find.bySemanticsLabel('Overnight Gap: -\$1,250'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Earnings: 0 Held'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Net Delta: +14.5 Δ'),
        findsOneWidget,
      );

      // Verify unified semantics label for the recommendation banner
      expect(
        find.bySemanticsLabel(
            'Recommendation: Hedge delta divergence with micro futures'),
        findsOneWidget,
      );
    });

    testWidgets(
        'renders fallback status headline semantics when no mitigations',
        (tester) async {
      final precomputedReport = RiskCopilotReport(
        generatedAt: DateTime.now(),
        overallScore: 90.0,
        overallSeverity: RiskCopilotSeverity.normal,
        statusHeadline:
            'No imminent earnings risk or gap vulnerability detected',
        summary: 'All safe',
        totalOvernightGapExposure: 0.0,
        earningsHazards: const [],
        deltaHedges: const [],
        topMitigations: const [],
        portfolioNetDelta: 0.0,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AgenticRiskCopilotCard(
                positions: const [],
                optionPositions: const [],
                precomputedReport: precomputedReport,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(
            'Recommendation: No imminent earnings risk or gap vulnerability detected'),
        findsOneWidget,
      );
    });

    testWidgets(
        'masks overnight gap dollars on card and full view when balances hidden',
        (tester) async {
      final accountStore = _MaskedAccountStore();

      final precomputedReport = RiskCopilotReport(
        generatedAt: DateTime.now(),
        overallScore: 60.0,
        overallSeverity: RiskCopilotSeverity.elevated,
        statusHeadline: 'Elevated overnight exposure',
        summary: 'Monitor gap risk.',
        totalOvernightGapExposure: 2478.0,
        earningsHazards: const [],
        deltaHedges: const [
          DeltaHedgeAssessment(
            symbol: 'SPY',
            netDelta: 209.7,
            targetDelta: 0.0,
            dollarDeltaPerOnePercent: 1225.0,
            driftStatus: DeltaDriftStatus.severeDrift,
            suggestedSharesHedge: -210,
            suggestedOptionHedge: 'Buy 4x \$585 Put (35 DTE)',
            hedgeRationale: 'Long delta drift (+209.7 Δ).',
            severity: RiskCopilotSeverity.high,
          ),
        ],
        gapRisks: const [
          GapRiskAssessment(
            symbol: 'SPY',
            notionalValue: 70800.0,
            estimatedGapPercent: 0.035,
            potentialDollarLoss: 2478.0,
            beta: 1.0,
            isLeveragedOrVolatile: false,
            hasShortOptionRisk: false,
            severity: RiskCopilotSeverity.elevated,
            warningMessage: 'Elevated gap exposure.',
            mitigationAction: 'Consider a collar.',
          ),
        ],
        topMitigations: const [],
        portfolioNetDelta: 209.7,
      );

      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ChangeNotifierProvider<AccountStore>.value(
          value: accountStore,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AgenticRiskCopilotCard(
                  positions: const [],
                  optionPositions: const [],
                  precomputedReport: precomputedReport,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('••••'), findsOneWidget);
      expect(find.textContaining('2,478'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ChangeNotifierProvider<AccountStore>.value(
          value: accountStore,
          child: MaterialApp(
            home: RiskCopilotWidget(
              instrumentPositions: const [],
              optionPositions: const [],
              precomputedReport: precomputedReport,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('••••'), findsWidgets);
      expect(find.textContaining('2,478'), findsNothing);
      expect(find.textContaining('1,225'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
