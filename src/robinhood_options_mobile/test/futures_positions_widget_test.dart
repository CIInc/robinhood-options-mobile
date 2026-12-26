import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/widgets/futures_positions_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeFirebaseAnalytics extends Fake implements FirebaseAnalytics {}

class FakeFirebaseAnalyticsObserver extends Fake
    implements FirebaseAnalyticsObserver {}

class FakeGenerativeService extends Fake implements GenerativeService {}

void main() {
  testWidgets('renders futures contracts, P&L summaries, and capped chart rows',
      (tester) async {
    _setViewport(tester);
    final positions = [
      _position('ESZ26', 'ES', 'E-mini S&P 500', 2, 5100, 20, 5, 10),
      _position('NQZ26', 'NQ', 'E-mini Nasdaq 100', -3, 18000, 25, 5, 15),
    ];

    await tester.pumpWidget(_app(positions, chartRowLimit: 1));
    await tester.pumpAndSettle();

    expect(find.text('Futures'), findsOneWidget);
    expect(
        find.text('2 positions, 5 contracts, charting top 1'), findsOneWidget);
    expect(find.text('E-mini S&P 500'), findsOneWidget);
    expect(find.text('ESZ26 +2'), findsOneWidget);
    expect(find.text('E-mini Nasdaq 100'), findsOneWidget);
    expect(find.text('NQZ26 -3'), findsOneWidget);
    expect(find.text('Open P&L'), findsWidgets);
    expect(find.text('Day P&L'), findsWidgets);
    expect(find.text('Realized'), findsWidgets);
    expect(find.text('\$45.00'), findsWidgets);
    expect(find.text('\$10.00'), findsWidgets);
    expect(find.text('\$25.00'), findsWidgets);
  });

  testWidgets('disables position navigation in aggregate view', (tester) async {
    _setViewport(tester);

    await tester.pumpWidget(
      _app([_position('ESZ26', 'ES', 'E-mini S&P 500', 2, 5100, 20, 5, 10)],
          disableNavigation: true),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('E-mini S&P 500'));
    await tester.pump();

    expect(
      find.text(
        'Trading actions are disabled in Aggregate View. Switch to a single account to trade.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('builds offscreen futures positions lazily', (tester) async {
    _setViewport(tester);
    final positions = List.generate(
      40,
      (index) => _position(
        'ES${index}Z26',
        'ES$index',
        'E-mini contract $index',
        1,
        5100,
        20,
        5,
        10,
      ),
    );

    await tester.pumpWidget(_app(positions, chartRowLimit: 1));
    await tester.pumpAndSettle();

    expect(find.text('ES39Z26 +1'), findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -10000));
    await tester.pumpAndSettle();

    expect(find.text('ES39Z26 +1'), findsOneWidget);
  });

  testWidgets('selects and resets a Notional Risk distribution chip',
      (tester) async {
    _setViewport(tester);
    final positions = [
      _position('ESZ26', '/ES:XCME', 'E-mini S&P 500', 2, 5100, 20, 5, 10),
      _position('NQZ26', '/NQ:XCME', 'E-mini Nasdaq 100', 1, 18000, 25, 5, 15),
    ];

    await tester.pumpWidget(_app(positions));
    await tester.pumpAndSettle();

    expect(find.text('Notional Risk'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);

    await tester.tap(find.text('ES').last);
    await tester.pumpAndSettle();

    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('tap to reset'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Reset'), findsNothing);
    expect(find.text('Total'), findsOneWidget);
  });

  testWidgets('shows row metrics only when showPositionDetails is enabled',
      (tester) async {
    _setViewport(tester);
    final positions = [
      _position('ESZ26', 'ES', 'E-mini S&P 500', 2, 5100, 20, 5, 10),
    ];

    await tester.pumpWidget(_app(positions, showPositionDetails: false));
    await tester.pumpAndSettle();
    expect(find.text('Total Cost'), findsNothing);

    await tester.pumpWidget(_app(positions, showPositionDetails: true));
    await tester.pumpAndSettle();
    expect(find.text('Total Cost'), findsOneWidget);
    expect(find.text('Margin Requirement'), findsOneWidget);
  });

  testWidgets('masks summary, chart, and donut values when balances are hidden',
      (tester) async {
    SharedPreferences.setMockInitialValues({'show_balances': false});
    final accountStore = AccountStore();
    await tester.runAsync(
      () => accountStore.loadSelectedAccountNumber('test_selected_account'),
    );
    _setViewport(tester);
    final positions = [
      _position('ESZ26', 'ES', 'E-mini S&P 500', 2, 5100, 20, 5, 10),
    ];

    await tester.pumpWidget(
      _app(positions, showPositionDetails: true, accountStore: accountStore),
    );
    await tester.pumpAndSettle();

    expect(
        find.text(OptionLiveActivitySession.maskedPlaceholder), findsWidgets);
    expect(find.text('\$20.00'), findsNothing);
  });
}

void _setViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Widget _app(
  List<dynamic> positions, {
  int? chartRowLimit,
  bool disableNavigation = false,
  bool showPositionDetails = false,
  AccountStore? accountStore,
}) {
  final brokerageUser =
      BrokerageUser(BrokerageSource.demo, 'test-user', null, null)
        ..showPositionDetails = showPositionDetails;
  final app = MaterialApp(
    home: Scaffold(
      body: CustomScrollView(
        slivers: [
          FuturesPositionsWidget(
            brokerageUser,
            DemoService(),
            positions,
            showList: true,
            chartRowLimit: chartRowLimit,
            disableNavigation: disableNavigation,
            analytics: FakeFirebaseAnalytics(),
            observer: FakeFirebaseAnalyticsObserver(),
            generativeService: FakeGenerativeService(),
            user: null,
            userDocRef: null,
          ),
        ],
      ),
    ),
  );
  if (accountStore != null) {
    return ChangeNotifierProvider<AccountStore>.value(
      value: accountStore,
      child: app,
    );
  }
  return app;
}

Map<String, dynamic> _position(
  String contractSymbol,
  String rootSymbol,
  String description,
  int quantity,
  double averagePrice,
  double openPnl,
  double dayPnl,
  double realizedPnl,
) {
  return {
    'contractId': contractSymbol,
    'quantity': quantity,
    'avgTradePrice': averagePrice,
    'lastTradePrice': averagePrice + 10,
    'notionalValue': averagePrice * quantity.abs() * 50,
    'openPnlCalc': openPnl,
    'dayPnlCalc': dayPnl,
    'realizedPnl': realizedPnl,
    'marginRequirement': 500,
    'product': {
      'symbol': rootSymbol,
      'displaySymbol': rootSymbol,
      'description': description,
    },
    'contract': {
      'rootSymbol': rootSymbol,
      'displaySymbol': contractSymbol,
      'multiplier': 50,
    },
  };
}
