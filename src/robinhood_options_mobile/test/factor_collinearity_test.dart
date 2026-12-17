import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/indicator_collinearity_service.dart';
import 'package:robinhood_options_mobile/widgets/factor_collinearity_heatmap_widget.dart';

void main() {
  group('IndicatorCollinearityService', () {
    test('catalog has 19 indicators across 5 orthogonal clusters', () {
      expect(IndicatorCollinearityService.indicatorCatalog.length, 19);
      final grouped = IndicatorCollinearityService.groupedByCluster();
      expect(grouped.keys.length, 5);
      final total =
          grouped.values.fold<int>(0, (acc, list) => acc + list.length);
      expect(total, 19);
    });

    test('computePearsonCorrelation handles identical, inverse and constant',
        () {
      expect(
        IndicatorCollinearityService.computePearsonCorrelation(
          [1, -1, 1, -1, 1],
          [1, -1, 1, -1, 1],
        ),
        1.0,
      );
      expect(
        IndicatorCollinearityService.computePearsonCorrelation(
          [1, -1, 1, -1, 1],
          [-1, 1, -1, 1, -1],
        ),
        -1.0,
      );
      expect(
        IndicatorCollinearityService.computePearsonCorrelation(
          [0, 0, 0, 0, 0],
          [1, -1, 1, -1, 1],
        ),
        0.0,
      );
    });

    test('detects >0.80 collinear pairs and raises VIF', () {
      final base = List<double>.generate(40, (i) => i % 3 == 0 ? 1.0 : -1.0);
      final orth = List<double>.generate(40, (i) => i % 2 == 0 ? 1.0 : -1.0);

      final analysis = IndicatorCollinearityService.computeFromSignalSeries({
        'momentum': base,
        'stochastic': List<double>.from(base),
        'adx': orth,
      }, lookbackBars: 40);

      expect(analysis.highCollinearityPairs, isNotEmpty);
      final warnings = IndicatorCollinearityService.detectSelectedCollinearity(
        {'momentum': true, 'stochastic': true, 'adx': true},
        analysis,
      );
      expect(warnings.length, 1);
      expect(warnings.first.correlation, 1.0);

      final rsiMetric = analysis.metrics.firstWhere((m) => m.key == 'momentum');
      final adxMetric = analysis.metrics.firstWhere((m) => m.key == 'adx');
      expect(rsiMetric.vif, greaterThan(2.0));
      expect(adxMetric.vif, lessThan(rsiMetric.vif));
    });
  });

  group('FactorCollinearityHeatmapWidget UI', () {
    testWidgets(
        'renders 19x19 heatmap, warning banner & tap-to-inspect at 320px',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final base = List<double>.generate(40, (i) => i % 3 == 0 ? 1.0 : -1.0);
      final analysis = IndicatorCollinearityService.computeFromSignalSeries({
        'momentum': base,
        'stochastic': List<double>.from(base),
      }, lookbackBars: 40);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FactorCollinearityHeatmapWidget(
                symbol: 'AAPL',
                analysis: analysis,
                enabledIndicators: const {
                  'momentum': true,
                  'stochastic': true,
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Signal Collinearity & VIF (AAPL)'), findsOneWidget);
      expect(find.text('-1.0 Inverse'), findsOneWidget);
      expect(find.text('+1.0 Redundant'), findsOneWidget);
      expect(
        find.textContaining('Multicollinearity Warning:'),
        findsOneWidget,
      );
      expect(find.text('Momentum'), findsWidgets);

      // Filter to Momentum cluster and tap a cell to inspect
      await tester.ensureVisible(find.text('Momentum').first);
      await tester.tap(find.text('Momentum').first);
      await tester.pumpAndSettle();

      expect(find.text('!'), findsWidgets);
      await tester.tap(find.text('!').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('Pearson r:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
