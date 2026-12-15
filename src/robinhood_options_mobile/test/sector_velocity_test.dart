import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/services/sector_velocity_service.dart';
import 'package:robinhood_options_mobile/widgets/sector_alignment_badge.dart';

List<double> _linearSeries(double start, double step, int count) {
  return List<double>.generate(count, (i) => start + i * step);
}

void main() {
  group('SectorVelocityService', () {
    test('computes 5d/20d relative velocity and classifies leading vs lagging',
        () {
      final spy = _linearSeries(100, 0.2, 25); // modest uptrend
      final sectorCloses = <String, List<double>>{
        'XLK': _linearSeries(100, 1.5, 25), // strong leader
        'XLF': _linearSeries(100, 1.0, 25), // leader
        'XLE': _linearSeries(100, 0.3, 25),
        'XLV': _linearSeries(100, 0.25, 25),
        'XLY': _linearSeries(100, 0.2, 25),
        'XLP': _linearSeries(100, 0.15, 25),
        'XLI': _linearSeries(100, 0.1, 25),
        'XLU': _linearSeries(100, 0.0, 25),
        'XLB': _linearSeries(100, -0.4, 25), // laggard
        'XLRE': _linearSeries(100, -0.6, 25), // laggard
        'XLC': _linearSeries(100, -0.8, 25), // laggard
      };

      final snapshot = SectorVelocityService.computeSnapshot(
        spyCloses: spy,
        sectorCloses: sectorCloses,
      );
      expect(snapshot.sectors.length, 11);
      expect(snapshot.findByEtf('XLK')?.alignment, SectorAlignment.leading);
      expect(snapshot.findByEtf('XLC')?.alignment, SectorAlignment.lagging);
      expect(snapshot.breadthPositive20dRatio, greaterThan(0.5));
      expect(snapshot.breadthOutperformingSpyRatio, lessThan(0.5));
    });

    test('pre-entry BUY gate blocks lagging sectors when enabled', () {
      final spy = _linearSeries(100, 0.2, 25);
      final snapshot = SectorVelocityService.computeSnapshot(
        spyCloses: spy,
        sectorCloses: {
          'XLK': _linearSeries(100, 1.5, 25),
          'XLF': _linearSeries(100, 0.2, 25),
          'XLE': _linearSeries(100, 0.1, 25),
          'XLC': _linearSeries(100, -0.8, 25),
        },
      );

      final blocked = SectorVelocityService.evaluatePreEntryGate(
        enabled: true,
        symbol: 'META', // resolves to XLC
        snapshot: snapshot,
      );
      expect(blocked.isBlocked, isTrue);
      expect(blocked.alignment, SectorAlignment.lagging);
      expect(blocked.sectorEtf, 'XLC');
      expect(blocked.rejectionReason, contains('Sector Breadth Gate'));

      final allowed = SectorVelocityService.evaluatePreEntryGate(
        enabled: true,
        symbol: 'AAPL', // resolves to XLK
        snapshot: snapshot,
      );
      expect(allowed.isBlocked, isFalse);
      expect(allowed.alignment, SectorAlignment.leading);

      final disabled = SectorVelocityService.evaluatePreEntryGate(
        enabled: false,
        symbol: 'META',
        snapshot: snapshot,
      );
      expect(disabled.isBlocked, isFalse);
    });
  });

  group('AgenticTradingConfig & SectorAlignmentBadge', () {
    test('round-trips enableSectorBreadthFilter in config', () {
      final cfg = AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        enableSectorBreadthFilter: true,
      );
      final json = cfg.toJson();
      expect(json['enableSectorBreadthFilter'], isTrue);
      final restored = AgenticTradingConfig.fromJson(json);
      expect(restored.enableSectorBreadthFilter, isTrue);
    });

    testWidgets('SectorAlignmentBadge renders cleanly at 320px width',
        (tester) async {
      const gate = SectorGateResult(
        isBlocked: true,
        alignment: SectorAlignment.lagging,
        sectorEtf: 'XLC',
        sectorName: 'Communication Services',
        velocityScore: -0.045,
        rejectionReason:
            'Sector Breadth Gate: Communication Services (XLC) lagging SPY (-4.5% velocity)',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectorAlignmentBadge(gate: gate),
                  SizedBox(height: 8),
                  SectorAlignmentBadge(gate: gate, expanded: true),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Sector Lagging'), findsWidgets);
    });
  });
}
