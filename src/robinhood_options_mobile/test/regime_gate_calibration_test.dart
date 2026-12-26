import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/backtesting_models.dart';
import 'package:robinhood_options_mobile/widgets/shared/regime_gate_calibration_card.dart';

void main() {
  group('TradeStrategyConfig & RegimeGateCalibration serialization', () {
    test('defaults regime gate flags to false and round-trips cleanly', () {
      final defaults = TradeStrategyConfig();
      expect(defaults.enableGexGammaFlipGate, isFalse);
      expect(defaults.enableSmartMoneyGate, isFalse);
      expect(defaults.enableEarningsBlackoutGate, isFalse);

      final updated = defaults.copyWith(
        enableGexGammaFlipGate: true,
        enableSmartMoneyGate: true,
        enableEarningsBlackoutGate: true,
      );
      final parsed = TradeStrategyConfig.fromJson(updated.toJson());
      expect(parsed.enableGexGammaFlipGate, isTrue);
      expect(parsed.enableSmartMoneyGate, isTrue);
      expect(parsed.enableEarningsBlackoutGate, isTrue);
    });

    test('round-trips RegimeGateCalibration JSON', () {
      const calibration = RegimeGateCalibration(
        enabledGates: ['GEX_GAMMA_FLIP', 'SMART_MONEY'],
        skippedByGex: 2,
        skippedBySmartMoney: 3,
        skippedByEarningsBlackout: 0,
        totalSkippedSignals: 5,
        winRateDelta: 5.6,
        profitFactorDelta: 0.4,
        sharpeDelta: 0.33,
        maxDrawdownDeltaPercent: -1.5,
      );
      final parsed = RegimeGateCalibration.fromJson(calibration.toJson());
      expect(parsed.enabledGates, calibration.enabledGates);
      expect(parsed.totalSkippedSignals, 5);
      expect(parsed.winRateDelta, 5.6);
      expect(parsed.maxDrawdownDeltaPercent, -1.5);
    });
  });

  group('RegimeGateTogglesSection', () {
    testWidgets('toggles all three gates cleanly on 320px width',
        (tester) async {
      bool gex = false;
      bool smart = false;
      bool earnings = false;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => RegimeGateTogglesSection(
                  enableGexGammaFlipGate: gex,
                  enableSmartMoneyGate: smart,
                  enableEarningsBlackoutGate: earnings,
                  onGexGammaFlipChanged: (v) => setState(() => gex = v),
                  onSmartMoneyChanged: (v) => setState(() => smart = v),
                  onEarningsBlackoutChanged: (v) =>
                      setState(() => earnings = v),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('GEX Gamma Flip Gate'));
      await tester.tap(find.text('Smart Money Accumulation Gate'));
      await tester.tap(find.text('Earnings Blackout Gate'));
      await tester.pumpAndSettle();

      expect(gex, isTrue);
      expect(smart, isTrue);
      expect(earnings, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('RegimeGateCalibrationCard', () {
    testWidgets('displays deltas, skipped counts, and semantics on 320px width',
        (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const calibration = RegimeGateCalibration(
        enabledGates: ['GEX_GAMMA_FLIP', 'SMART_MONEY', 'EARNINGS_BLACKOUT'],
        skippedByGex: 2,
        skippedBySmartMoney: 3,
        skippedByEarningsBlackout: 1,
        totalSkippedSignals: 6,
        winRateDelta: 7.4,
        profitFactorDelta: 0.54,
        sharpeDelta: 0.44,
        maxDrawdownDeltaPercent: -2.0,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: RegimeGateCalibrationCard(calibration: calibration),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('6 skipped'), findsOneWidget);
      expect(find.text('+7.40%'), findsOneWidget);
      expect(find.text('+0.54'), findsOneWidget);
      expect(find.text('+0.44'), findsOneWidget);
      expect(find.text('-2.00%'), findsOneWidget);
      expect(
        find.textContaining('GEX: 2, Smart Money: 3, Earnings: 1'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      handle.dispose();
    });
  });
}
