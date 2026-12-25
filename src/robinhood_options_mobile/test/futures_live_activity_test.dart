import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';
import 'package:robinhood_options_mobile/widgets/futures_live_activity_sheet.dart';

Map<String, dynamic> _mockFuturesPosition({
  String contractId = 'ESZ26',
  String displaySymbol = '/ES',
  String contractSymbol = 'ESZ26',
  String description = 'E-mini S&P 500',
  double quantity = 2.0,
  double avgTradePrice = 5100.0,
  double lastTradePrice = 5120.0,
  double previousClosePrice = 5090.0,
  double multiplier = 50.0,
  String? expirationDate,
}) {
  return {
    'contractId': contractId,
    'quantity': quantity,
    'avgTradePrice': avgTradePrice,
    'lastTradePrice': lastTradePrice,
    'previousClosePrice': previousClosePrice,
    'notionalValue': lastTradePrice * quantity.abs() * multiplier,
    'marginRequirement': 12000.0,
    'product': {
      'symbol': displaySymbol,
      'displaySymbol': displaySymbol,
      'description': description,
    },
    'contract': {
      'rootSymbol': 'ES',
      'displaySymbol': contractSymbol,
      'multiplier': multiplier,
      if (expirationDate != null) 'expirationDate': expirationDate,
    },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Futures Live Activity model & service', () {
    late LiveActivityService service;

    setUp(() {
      service = LiveActivityService.instance;
      service.clearInternalState();
    });

    test('fromFuturesPosition computes long stop and signed P&L accurately',
        () {
      final pos = _mockFuturesPosition(
        quantity: 2.0,
        avgTradePrice: 5100.0,
        lastTradePrice: 5120.0,
        multiplier: 50.0,
      );

      final session = OptionLiveActivitySession.fromFuturesPosition(
        pos,
        trailingStopPercent: 5.0,
      );

      expect(session.sessionKind, LiveActivitySessionKind.futuresPosition);
      expect(session.positionId, 'futures_ESZ26');
      expect(session.symbol, 'ESZ26');
      expect(session.strategy, 'Futures Long');
      expect(session.direction, 'debit');
      expect(session.optionType, 'futures');
      expect(session.currentPrice, 5120.0);
      expect(session.marketValue, closeTo(5120.0 * 2 * 50, 0.01));
      expect(session.gainLoss, closeTo(2000.0, 0.01));
      expect(session.trailingStopPrice, closeTo(5120.0 * 0.95, 0.01));
      expect(session.isTrailingStopTriggered, isFalse);
      expect(session.statusText, 'Futures Active');

      final masked = session.toChannelPayload(maskBalances: true);
      expect(masked['balancesMasked'], isTrue);
      expect(masked['marketValue'], 0.0);
      expect(masked['gainLoss'], 0.0);
      expect(masked['sessionKind'], 'futuresPosition');
    });

    test(
        'short futures position preserves signed value and trails above trough',
        () {
      final pos = _mockFuturesPosition(
        contractId: 'NQZ26',
        contractSymbol: 'NQZ26',
        quantity: -1.0,
        avgTradePrice: 18000.0,
        lastTradePrice: 18200.0,
        multiplier: 20.0,
      );

      var session = OptionLiveActivitySession.fromFuturesPosition(
        pos,
        trailingStopPercent: 2.0,
      );

      expect(session.strategy, 'Futures Short');
      expect(session.direction, 'credit');
      expect(session.marketValue, closeTo(-18200.0 * 20, 0.01));
      expect(session.gainLoss, closeTo(-4000.0, 0.01));
      expect(session.trailingStopPrice, closeTo(18200.0 * 1.02, 0.01));

      // Lower price improves short trough and ratchets stop down
      session = session.copyWithUpdatedFuturesPosition(
        _mockFuturesPosition(
          contractId: 'NQZ26',
          contractSymbol: 'NQZ26',
          quantity: -1.0,
          avgTradePrice: 18000.0,
          lastTradePrice: 17500.0,
          multiplier: 20.0,
        ),
      );
      expect(session.peakPrice, 17500.0);
      expect(session.trailingStopPrice, closeTo(17500.0 * 1.02, 0.01));
      expect(session.isTrailingStopTriggered, isFalse);

      // Reversal above stop triggers alert
      session = session.copyWithUpdatedFuturesPosition(
        _mockFuturesPosition(
          contractId: 'NQZ26',
          contractSymbol: 'NQZ26',
          quantity: -1.0,
          avgTradePrice: 18000.0,
          lastTradePrice: 17900.0,
          multiplier: 20.0,
        ),
      );
      expect(session.isTrailingStopTriggered, isTrue);
      expect(session.statusText, 'STOP TRIGGERED');
    });

    test('LiveActivityService starts, updates, and ends futures tracking',
        () async {
      final pos = _mockFuturesPosition(
        expirationDate:
            DateTime.now().add(const Duration(days: 10)).toIso8601String(),
      );
      final id = OptionLiveActivitySession.futuresPositionId(pos);

      final session = await service.startFuturesPositionActivity(
        pos,
        trailingStopPercent: 5.0,
      );
      expect(session, isNotNull);
      expect(service.isPositionTracked(id), isTrue);

      final updated = await service.updateTrailingStopPercent(id, 10.0);
      expect(updated?.trailingStopPercent, 10.0);
      expect(updated?.statusText, 'Futures Active');

      final ended = await service.endOptionPositionActivity(id);
      expect(ended, isTrue);
      expect(service.isPositionTracked(id), isFalse);
    });

    testWidgets('FuturesLiveActivitySheet renders and toggles session',
        (WidgetTester tester) async {
      final pos = _mockFuturesPosition(
        expirationDate:
            DateTime.now().add(const Duration(days: 10)).toIso8601String(),
      );
      final id = OptionLiveActivitySession.futuresPositionId(pos);
      bool changed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => FuturesLiveActivitySheet(
                        position: pos,
                        liveActivityService: service,
                        onSessionChanged: () => changed = true,
                      ),
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('ESZ26'), findsWidgets);
      expect(find.text('LONG'), findsOneWidget);
      expect(find.text('Trailing Stop Loss'), findsOneWidget);
      expect(find.text('Start Live Activity & Dynamic Island'), findsOneWidget);

      await tester.tap(find.text('Start Live Activity & Dynamic Island'));
      await tester.pumpAndSettle();

      expect(changed, isTrue);
      expect(service.isPositionTracked(id), isTrue);

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Update Trailing Stop'), findsOneWidget);
      expect(find.text('End Live Activity'), findsOneWidget);

      await tester.tap(find.text('End Live Activity'));
      await tester.pumpAndSettle();

      expect(service.isPositionTracked(id), isFalse);
    });

    testWidgets(
        'supports starting futures Live Activity with trailing stop Off',
        (WidgetTester tester) async {
      final pos = _mockFuturesPosition(
        contractId: 'CLZ26',
        contractSymbol: 'CLZ26',
        expirationDate:
            DateTime.now().add(const Duration(days: 10)).toIso8601String(),
      );
      final id = OptionLiveActivitySession.futuresPositionId(pos);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => FuturesLiveActivitySheet(
                        position: pos,
                        liveActivityService: service,
                      ),
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Stop Trigger Price'), findsNothing);
      await tester.tap(find.text('Start Live Activity & Dynamic Island'));
      await tester.pumpAndSettle();

      final session = service.getSession(id);
      expect(session, isNotNull);
      expect(session!.hasTrailingStop, isFalse);
      expect(session.trailingStopPercent, 0.0);
      expect(session.trailingStopPrice, 0.0);
      expect(session.isTrailingStopTriggered, isFalse);
    });
  });
}
