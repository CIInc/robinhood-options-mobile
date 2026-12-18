import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/gamma_exposure_model.dart';
import 'package:robinhood_options_mobile/services/gamma_exposure_repository.dart';
import 'package:robinhood_options_mobile/widgets/gamma_exposure_widget.dart';
import 'package:robinhood_options_mobile/widgets/zero_dte_gex_radar_widget.dart';

GammaExposureData _sample0DteData({int? updatedAt}) {
  return GammaExposureData(
    symbol: 'SPY',
    spotPrice: 595.0,
    totalCallGEX: 85000000,
    totalPutGEX: 32000000,
    totalNetGEX: 53000000,
    gammaFlip: 592.0,
    maxGammaStrike: 600.0,
    callWall: 600.0,
    putWall: 590.0,
    pinMagnetStrike: 600.0,
    pinMagnetStrength: 64,
    charmDecay1h: -12500,
    charmDecay3h: -37500,
    estimatedRehedgeShares: 12500,
    gexByStrike: const [
      GexStrikeLevel(
        strike: 590,
        callGamma: 0.02,
        putGamma: 0.05,
        callOI: 1200,
        putOI: 4200,
        callGEX: 8000000,
        putGEX: 22000000,
        netGEX: -14000000,
      ),
      GexStrikeLevel(
        strike: 595,
        callGamma: 0.05,
        putGamma: 0.04,
        callOI: 3100,
        putOI: 2800,
        callGEX: 24000000,
        putGEX: 10000000,
        netGEX: 14000000,
      ),
      GexStrikeLevel(
        strike: 600,
        callGamma: 0.06,
        putGamma: 0.01,
        callOI: 6500,
        putOI: 900,
        callGEX: 53000000,
        putGEX: 3000000,
        netGEX: 50000000,
      ),
    ],
    dealerPositioning: DealerPositioning.longGamma,
    signalStrength: 78,
    updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
    expirationFilter: '0dte',
  );
}

void main() {
  group('GammaExposureData 0DTE extensions', () {
    test('serializes pinMagnetStrike, charm decay, and staleness', () {
      final now = DateTime(2026, 12, 17, 15, 0);
      final fresh = _sample0DteData(updatedAt: now.millisecondsSinceEpoch);
      final roundTrip = GammaExposureData.fromJson(fresh.toJson());

      expect(roundTrip.pinMagnetStrike, 600.0);
      expect(roundTrip.pinMagnetStrength, 64);
      expect(roundTrip.charmDecay1h, -12500);
      expect(roundTrip.charmDecay3h, -37500);
      expect(roundTrip.estimatedRehedgeShares, 12500);
      expect(roundTrip.isIntradayStale(now: now), isFalse);

      final stale = _sample0DteData(
        updatedAt:
            now.subtract(const Duration(minutes: 6)).millisecondsSinceEpoch,
      );
      expect(stale.isIntradayStale(now: now), isTrue);
    });

    test('GammaExposureRepository caches snapshots per symbol and filter', () {
      GammaExposureRepository.clearCache();
      final sample = _sample0DteData();
      GammaExposureRepository.putMemoryCache(
        'SPY',
        sample,
        expirationFilter: '0dte',
      );
      expect(
        GammaExposureRepository.getCachedMemory(
          'spy',
          expirationFilter: '0dte',
        )?.pinMagnetStrike,
        600.0,
      );
      expect(
        GammaExposureRepository.getCachedMemory(
          'SPY',
          expirationFilter: '1dte',
        ),
        isNull,
      );
    });
  });

  group('ZeroDteGexRadarWidget', () {
    testWidgets(
        'renders pin magnet, zero gamma flip, charm meter, and 0DTE/1DTE chips',
        (tester) async {
      String? lastFilter;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ZeroDteGexRadarWidget(
                symbol: 'SPY',
                initialData: _sample0DteData(),
                onFetchData: (sym, filter) async {
                  lastFilter = filter;
                  return _sample0DteData();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SPY 0DTE Radar'), findsOneWidget);
      expect(find.text('4PM Pin Magnet'), findsOneWidget);
      expect(find.text('Zero Gamma Flip'), findsOneWidget);
      expect(find.textContaining('MM Re-Hedge: Buy Pressure'), findsOneWidget);
      expect(find.text('PIN'), findsOneWidget);

      await tester.tap(find.text('1DTE'));
      await tester.pumpAndSettle();
      expect(lastFilter, '1dte');
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders cleanly at 320px width and throttles spot stream',
        (tester) async {
      final controller = StreamController<double>();
      addTearDown(controller.close);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: ZeroDteGexRadarWidget(
                  symbol: 'QQQ',
                  initialData: _sample0DteData(),
                  spotPriceStream: controller.stream,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      controller.add(596.25);
      controller.add(597.50);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('597.50'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('GammaExposurePage switches to 0DTE GEX & Pin Radar',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: GammaExposurePage(
            symbol: 'SPY',
            spotPrice: 595.0,
            initialShowZeroDteRadar: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gamma Exposure — SPY'), findsOneWidget);
      expect(find.text('GEX Profile'), findsOneWidget);
      expect(find.text('0DTE GEX & Pin'), findsOneWidget);
      expect(find.text('0DTE Squeeze'), findsOneWidget);
      expect(find.text('SPY 0DTE Radar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
