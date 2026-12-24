import 'dart:collection';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/trade_signal_notification.dart';
import 'package:robinhood_options_mobile/model/trade_signal_notification_settings.dart';
import 'package:robinhood_options_mobile/model/trade_signal_notifications_store.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/widgets/trade_signal_notifications_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTradeSignalNotificationsStore extends TradeSignalNotificationsStore {
  final List<TradeSignalNotification> items;

  _FakeTradeSignalNotificationsStore(this.items);

  @override
  UnmodifiableListView<TradeSignalNotification> get notifications =>
      UnmodifiableListView(items);

  @override
  int get unreadCount => items.where((n) => !n.read).length;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<(User, DocumentReference<User>, FakeFirebaseFirestore)>
      seedUser() async {
    final fakeFirestore = FakeFirebaseFirestore();
    final user = User(
      name: 'Test Trader',
      dateCreated: DateTime(2026, 1, 1),
      devices: const [],
      brokerageUsers: const [],
      tradeSignalNotificationSettings: TradeSignalNotificationSettings(
        enabled: true,
        signalTypes: const ['BUY', 'SELL'],
        includeHold: false,
        minConfidence: 0.7,
      ),
    );
    final userDocRef =
        fakeFirestore.collection('users').doc('user_1').withConverter<User>(
              fromFirestore: (snap, _) => User.fromJson(snap.data()!),
              toFirestore: (u, _) => u.toJson(),
            );
    await userDocRef.set(user);
    return (user, userDocRef, fakeFirestore);
  }

  InstrumentPosition makePosition(
      String symbol, double qty, double avg, double last) {
    final pos = InstrumentPosition(
      'https://example.com/positions/$symbol/',
      'https://example.com/instruments/$symbol/',
      'https://example.com/accounts/acc_1/',
      'acc_1',
      avg,
      0,
      qty,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      false,
      DateTime(2026, 12, 1),
      DateTime(2026, 1, 1),
    );
    pos.instrumentObj = Instrument.forSymbol(symbol)
      ..quoteObj = Quote(
        lastTradePrice: last,
        lastExtendedHoursTradePrice: null,
        previousClose: avg,
        adjustedPreviousClose: avg,
        previousCloseDate: DateTime(2026, 12, 22),
        symbol: symbol,
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'consolidated',
        updatedAt: DateTime(2026, 12, 23),
        askSize: 100,
        bidSize: 100,
        instrument: 'https://example.com/instruments/$symbol/',
        instrumentId: 'id_$symbol',
      );
    return pos;
  }

  testWidgets(
      'opens quick controls sheet from inbox and persists preference toggle',
      (WidgetTester tester) async {
    final (user, userDocRef, fakeFirestore) = await seedUser();
    final userStore = BrokerageUserStore([
      BrokerageUser(BrokerageSource.demo, 'demo_user', null, null),
    ], 0);
    final accountStore = AccountStore();
    final instStore = InstrumentPositionStore()
      ..add(makePosition('AAPL', 10, 100, 110));
    final notification = TradeSignalNotification(
      id: 'sig_1',
      symbol: 'AAPL',
      signal: 'BUY',
      title: 'BUY AAPL',
      body: 'Momentum breakout on daily chart',
      timestamp: DateTime.now(),
      interval: '1d',
      price: 110.0,
      confidence: 0.85,
      read: false,
    );
    final TradeSignalNotificationsStore notifStore =
        _FakeTradeSignalNotificationsStore([notification]);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: notifStore),
          ChangeNotifierProvider.value(value: userStore),
          ChangeNotifierProvider.value(value: accountStore),
          ChangeNotifierProvider.value(value: instStore),
        ],
        child: MaterialApp(
          home: TradeSignalNotificationsPage(
            user: user,
            userDocRef: userDocRef,
          ),
        ),
      ),
    );

    expect(find.text('Alerts On · BUY/SELL · 70%+'), findsOneWidget);
    expect(find.text('10 sh · +10.0%'), findsOneWidget);

    // Mask balances and confirm inline badge hides quantity.
    accountStore.toggleShowBalances();
    await tester.pump();
    expect(find.text('Held · +10.0%'), findsOneWidget);
    expect(find.text('10 sh · +10.0%'), findsNothing);

    // Open Quick Alert Controls sheet and pause alerts.
    await tester.tap(find.byTooltip('Quick Alert Controls'));
    await tester.pumpAndSettle();

    expect(find.text('Quick Alert Controls'), findsOneWidget);
    expect(find.textContaining('Lock-screen push alerts never include'),
        findsOneWidget);

    await tester.tap(find.text('Trade Signal Alerts'));
    await tester.pumpAndSettle();

    expect(user.tradeSignalNotificationSettings?.enabled, false);
    final saved = await fakeFirestore.collection('users').doc('user_1').get();
    final savedSettings = saved.data()?['tradeSignalNotificationSettings']
        as Map<String, dynamic>;
    expect(savedSettings['enabled'], false);
  });

  testWidgets('renders signal context sheet with privacy-safe account scope',
      (WidgetTester tester) async {
    final (user, userDocRef, fakeFirestore) = await seedUser();
    final userStore = BrokerageUserStore([
      BrokerageUser(BrokerageSource.demo, 'demo_user', null, null),
    ], 0);
    final accountStore = AccountStore()..toggleShowBalances();
    final instStore = InstrumentPositionStore()
      ..add(makePosition('NVDA', 5, 100, 120));
    final TradeSignalNotificationsStore notifStore =
        _FakeTradeSignalNotificationsStore([
      TradeSignalNotification(
        id: 'sig_2',
        symbol: 'NVDA',
        signal: 'BUY',
        title: 'BUY NVDA',
        body: 'Bullish setup',
        timestamp: DateTime.now(),
        interval: '1h',
        price: 120.0,
        confidence: 0.82,
        read: false,
      ),
    ]);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: notifStore),
          ChangeNotifierProvider.value(value: userStore),
          ChangeNotifierProvider.value(value: accountStore),
          ChangeNotifierProvider.value(value: instStore),
        ],
        child: MaterialApp(
          home: TradeSignalNotificationsPage(
            user: user,
            userDocRef: userDocRef,
          ),
        ),
      ),
    );

    await tester.tap(find.text('BUY NVDA'));
    await tester.pumpAndSettle();

    expect(find.text('Selected Account Context'), findsOneWidget);
    expect(find.text('Held (quantities & balances hidden)'), findsOneWidget);
    expect(find.text('Open NVDA'), findsOneWidget);
    expect(find.text('Track NVDA'), findsOneWidget);
  });
}
