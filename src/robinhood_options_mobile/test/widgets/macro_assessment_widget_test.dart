import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';
import 'package:robinhood_options_mobile/widgets/macro_assessment_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_mocks.dart';

class _SlowRefreshAgenticProvider extends AgenticTradingProvider {
  Completer<void>? refreshCompleter;

  @override
  Future<void> fetchMacroAssessment({
    bool forceRefresh = false,
    bool includeAiAnalysis = false,
  }) async {
    refreshCompleter = Completer<void>();
    await refreshCompleter!.future;
  }
}

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'MacroAssessmentWidget renders without RenderFlex overflow during refresh on 320px viewport',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final provider = _SlowRefreshAgenticProvider();
    provider.previousMacroAssessmentForTesting = MacroAssessment.fromMap({
      'status': 'RISK_ON',
      'score': 72,
      'confidence': 84,
      'economicCycle': 'Expansion',
      'reason': 'Constructive breadth',
    });
    provider.macroAssessmentForTesting = MacroAssessment.fromMap({
      'status': 'RISK_OFF',
      'score': 35,
      'confidence': 88,
      'economicCycle': 'Recession Watch',
      'reason': 'Elevated volatility',
      'indicators': {
        'vix': {'value': 28.4, 'signal': 'BEARISH', 'trend': 'Rising'},
        'tnx': {'value': 4.45, 'signal': 'NEUTRAL', 'trend': 'Flat'},
        'marketTrend': {'value': 560.12, 'signal': 'BEARISH', 'trend': 'Down'},
      },
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AgenticTradingProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(12),
              child: MacroAssessmentWidget(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Macro Market State'), findsOneWidget);
    expect(find.text('SHIFT'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Trigger refresh so _isLoading == true adds the spinner next to RISK_OFF
    await tester.tap(find.text('Refresh'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);

    provider.refreshCompleter?.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale cached assessment is labeled and refreshed on display',
      (tester) async {
    final provider = _SlowRefreshAgenticProvider();
    provider.macroAssessmentForTesting = MacroAssessment.fromMap({
      'status': 'NEUTRAL',
      'score': 50,
      'confidence': 70,
      'reason': 'Cached assessment',
      'timestamp': DateTime.now()
          .subtract(const Duration(hours: 8))
          .millisecondsSinceEpoch,
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AgenticTradingProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(body: MacroAssessmentWidget()),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Stale · showing last available data'), findsOneWidget);
    expect(provider.refreshCompleter, isNotNull);

    provider.refreshCompleter!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
