import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/forex_quote.dart';
import 'package:robinhood_options_mobile/model/order_template.dart';
import 'package:robinhood_options_mobile/model/order_template_store.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/trade_forex_widget.dart';

class _FakeBrokerageService implements IBrokerageService {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeAnalytics implements FirebaseAnalytics {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeObserver implements FirebaseAnalyticsObserver {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _InMemoryTemplateStore extends ChangeNotifier
    implements OrderTemplateStore {
  final List<OrderTemplate> _seed;
  _InMemoryTemplateStore(List<OrderTemplate> seed)
      : _seed = List<OrderTemplate>.from(seed);

  @override
  List<OrderTemplate> get templates => _seed;

  @override
  Future<void> loadTemplates(String userId) async {}

  @override
  Future<void> addTemplate(OrderTemplate template) async {
    _seed.removeWhere((t) => t.id == template.id);
    _seed.add(template);
    notifyListeners();
  }

  @override
  Future<void> deleteTemplate(String id) async {
    _seed.removeWhere((t) => t.id == id);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

ForexHolding _makeHolding(String code, double markPrice) {
  final holding = ForexHolding.fromJson({
    'account_id': 'acct-1',
    'cost_bases': const [],
    'created_at': '2026-01-01T00:00:00Z',
    'currency': {
      'brand_color': '#F7931A',
      'code': code,
      'id': 'curr-$code',
      'increment': '0.00000001',
      'name': code,
      'type': 'cryptocurrency',
    },
    'currency_pair_id': 'pair-$code',
    'id': 'hold-$code',
    'quantity': '10.0',
    'quantity_available': '10.0',
    'quantity_held_for_buy': '0',
    'quantity_held_for_sell': '0',
    'updated_at': '2026-01-01T00:00:00Z',
  });
  holding.quoteObj = ForexQuote.fromJson({
    'ask_price': markPrice.toString(),
    'bid_price': markPrice.toString(),
    'mark_price': markPrice.toString(),
    'high_price': markPrice.toString(),
    'low_price': markPrice.toString(),
    'open_price': markPrice.toString(),
    'symbol': '$code-USD',
    'id': 'pair-$code',
    'volume': '0',
  });
  return holding;
}

void main() {
  Widget buildSubject(OrderTemplateStore store, ForexHolding holding) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<OrderTemplateStore>.value(value: store),
        ChangeNotifierProvider<AccountStore>(create: (_) => AccountStore()),
      ],
      child: MaterialApp(
        home: TradeForexWidget(
          BrokerageUser(BrokerageSource.demo, 'demo', null, null),
          _FakeBrokerageService(),
          analytics: _FakeAnalytics(),
          observer: _FakeObserver(),
          holding: holding,
        ),
      ),
    );
  }

  testWidgets('shows empty state when no templates exist', (tester) async {
    await tester.pumpWidget(
      buildSubject(_InMemoryTemplateStore(const []), _makeHolding('ETH', 3000)),
    );
    await tester.tap(find.byTooltip('Order Templates'));
    await tester.pumpAndSettle();

    expect(find.textContaining('No saved order templates yet'), findsOneWidget);
  });

  testWidgets('cross-symbol template resets limit price to live quote',
      (tester) async {
    final now = DateTime.now();
    final btcTemplate = OrderTemplate(
      id: 't1',
      userId: 'u1',
      name: 'BTC Dip Limit',
      symbol: 'BTC',
      positionType: 'Buy',
      orderType: 'Limit',
      timeInForce: 'gfd',
      quantity: 2,
      price: 95000,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      buildSubject(
        _InMemoryTemplateStore([btcTemplate]),
        _makeHolding('ETH', 3000),
      ),
    );

    await tester.tap(find.byTooltip('Order Templates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BTC Dip Limit'));
    await tester.pumpAndSettle();

    expect(find.text('3000.0'), findsOneWidget);
    expect(find.text('95000.0'), findsNothing);
    expect(
      find.textContaining('price reset to live quote for ETH'),
      findsOneWidget,
    );
  });

  testWidgets('deleting a template shows undo snackbar and restores it',
      (tester) async {
    final now = DateTime.now();
    final store = _InMemoryTemplateStore([
      OrderTemplate(
        id: 't-del',
        userId: 'u1',
        name: 'Quick BTC Buy',
        symbol: 'BTC',
        positionType: 'Buy',
        orderType: 'Market',
        timeInForce: 'gtc',
        quantity: 1,
        createdAt: now,
        updatedAt: now,
      ),
    ]);

    await tester.pumpWidget(buildSubject(store, _makeHolding('BTC', 90000)));
    await tester.tap(find.byTooltip('Order Templates'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete template'));
    await tester.pumpAndSettle();

    expect(store.templates, isEmpty);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(store.templates.map((t) => t.id), ['t-del']);
  });

  testWidgets('save dialog exposes Any symbol toggle and warns when signed out',
      (tester) async {
    await tester.pumpWidget(
      buildSubject(_InMemoryTemplateStore(const []), _makeHolding('ETH', 3000)),
    );
    await tester.tap(find.byTooltip('Order Templates'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save current as template'));
    await tester.pumpAndSettle();

    expect(find.text('Any symbol'), findsOneWidget);
    expect(find.text('Pinned to ETH'), findsOneWidget);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('Applies to any crypto or forex pair'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '  Any Market Buy  ',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to save order templates.'), findsOneWidget);
  });
}
