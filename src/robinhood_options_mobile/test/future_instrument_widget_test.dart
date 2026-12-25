import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/future_historicals.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/widgets/future_instrument_widget.dart';

class _FakeAnalytics extends Fake implements FirebaseAnalytics {}

class _FakeObserver extends Fake implements FirebaseAnalyticsObserver {}

class _FakeGenerativeService extends Fake implements GenerativeService {}

class _RecordingDemoService extends DemoService {
  final List<ChartDateSpan> requestedSpans = [];

  @override
  Future<FutureHistoricals?> getFuturesHistoricals(
    BrokerageUser user,
    String id, {
    Bounds chartBoundsFilter = Bounds.regular,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
  }) async {
    requestedSpans.add(chartDateSpanFilter);
    final now = DateTime.now();
    return FutureHistoricals(
      id,
      'ESZ26',
      '5minute',
      chartDateSpanFilter.name,
      chartBoundsFilter.name,
      [
        InstrumentHistorical(
          now.subtract(const Duration(hours: 2)),
          5100,
          5105,
          5110,
          5095,
          100,
          'regular',
          false,
        ),
        InstrumentHistorical(
          now,
          5105,
          5120,
          5125,
          5100,
          150,
          'regular',
          false,
        ),
      ],
    );
  }
}

void main() {
  testWidgets('switches chart timeframe chips and requests matching span',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final service = _RecordingDemoService();
    final brokerageUser =
        BrokerageUser(BrokerageSource.demo, 'test-user', null, null)
          ..refreshEnabled = false;
    final position = <String, dynamic>{
      'contractId': 'ESZ26',
      'quantity': 2,
      'avgTradePrice': 5100,
      'lastTradePrice': 5120,
      'previousClosePrice': 5090,
      'notionalValue': 512000,
      'openPnlCalc': 2000,
      'dayPnlCalc': 3000,
      'marginRequirement': 12000,
      'product': {
        'symbol': '/ES',
        'displaySymbol': '/ES',
        'description': 'E-mini S&P 500',
      },
      'contract': {
        'rootSymbol': 'ES',
        'displaySymbol': 'ESZ26',
        'multiplier': 50,
      },
    };

    await tester.pumpWidget(
      MaterialApp(
        home: FutureInstrumentWidget(
          brokerageUser: brokerageUser,
          service: service,
          position: position,
          analytics: _FakeAnalytics(),
          observer: _FakeObserver(),
          generativeService: _FakeGenerativeService(),
          user: null,
          userDocRef: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(service.requestedSpans, [ChartDateSpan.day]);
    expect(find.text('1D'), findsOneWidget);
    expect(find.text('1W'), findsOneWidget);
    expect(find.text('1M'), findsOneWidget);
    expect(find.text('LONG'), findsOneWidget);

    await tester.tap(find.text('1M'));
    await tester.pumpAndSettle();

    expect(service.requestedSpans.last, ChartDateSpan.month);

    await tester.tap(find.text('1Y'));
    await tester.pumpAndSettle();

    expect(service.requestedSpans.last, ChartDateSpan.year);
  });
}
