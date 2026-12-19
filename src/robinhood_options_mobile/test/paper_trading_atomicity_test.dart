import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';

class _TestUser extends Fake implements firebase_auth.User {
  @override
  String get uid => 'user-atomicity';
}

Instrument _makeInstrument({String symbol = 'PCAR', String? url}) {
  return Instrument(
    id: 'id_$symbol',
    url: url ?? 'https://api.robinhood.com/instruments/$symbol/',
    quote: 'quote',
    fundamentals: 'fundamentals',
    splits: 'splits',
    state: 'active',
    market: 'market',
    name: '$symbol Inc.',
    tradeable: true,
    tradability: 'tradable',
    symbol: symbol,
    bloombergUnique: 'bloombergUnique',
    country: 'US',
    type: 'stock',
    rhsTradability: 'tradable',
    fractionalTradability: 'tradable',
    isSpac: false,
    isTest: false,
    ipoAccessSupportsDsp: false,
    dateCreated: DateTime(2026, 1, 1),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'concurrent close-only sells on the same store commit once without '
      'duplicate fills or phantom shorts', () async {
    final firestore = FakeFirebaseFirestore();
    final user = _TestUser();
    final buyInstrument = _makeInstrument(
      symbol: 'PCAR',
      url:
          'https://api.robinhood.com/instruments/225b8ff3-97c1-4665-beee-184ce2d1f293/',
    );
    final sellInstrument = _makeInstrument(
      symbol: 'PCAR',
      url: 'https://api.robinhood.com/instruments/PCAR/',
    );

    final store = PaperTradingStore(
      firestore: firestore,
      isMarketOpen: () => true,
    );
    await store.ensureLoaded(user);
    await store.executeStockOrder(
      instrument: buyInstrument,
      quantity: 5,
      price: 103.50,
      side: 'buy',
      orderType: 'Market',
      orderId: 'paper_buy_1',
    );

    final results = await Future.wait([
      store
          .submitStockOrder(
            instrument: sellInstrument,
            quantity: 5,
            side: 'sell',
            orderType: 'market',
            marketPrice: 103.70,
            allowShort: false,
          )
          .then<String>((_) => 'ok')
          .catchError((e) => 'err:$e'),
      store
          .submitStockOrder(
            instrument: sellInstrument,
            quantity: 5,
            side: 'sell',
            orderType: 'market',
            marketPrice: 103.70,
            allowShort: false,
          )
          .then<String>((_) => 'ok')
          .catchError((e) => 'err:$e'),
    ]);

    expect(results.where((r) => r == 'ok').length, 1);
    expect(results.where((r) => r.startsWith('err:')).length, 1);

    final accountDoc = await firestore
        .collection('user')
        .doc(user.uid)
        .collection('paper_account')
        .doc('main')
        .get();
    final ordersSnap = await firestore
        .collection('user')
        .doc(user.uid)
        .collection('paper_orders')
        .get();

    expect(accountDoc.data()?['positions'], isEmpty);
    expect(ordersSnap.docs.length, 2); // 1 buy + 1 sell
    expect(
      accountDoc.data()?['cashBalance'],
      closeTo(100000.0 + (103.70 - 103.50) * 5, 1e-6),
    );
  });

  test(
      'stale second store cannot double-sell or overwrite positions on '
      'close-only sell', () async {
    final firestore = FakeFirebaseFirestore();
    final user = _TestUser();
    final buyInstrument = _makeInstrument(
      symbol: 'PCAR',
      url:
          'https://api.robinhood.com/instruments/225b8ff3-97c1-4665-beee-184ce2d1f293/',
    );
    final sellInstrument = _makeInstrument(
      symbol: 'PCAR',
      url: 'https://api.robinhood.com/instruments/PCAR/',
    );

    final storeA = PaperTradingStore(
      firestore: firestore,
      isMarketOpen: () => true,
    );
    final storeB = PaperTradingStore(
      firestore: firestore,
      isMarketOpen: () => true,
    );
    await storeA.ensureLoaded(user);
    await storeA.executeStockOrder(
      instrument: buyInstrument,
      quantity: 5,
      price: 103.50,
      side: 'buy',
      orderType: 'Market',
      orderId: 'paper_buy_1',
    );
    await storeB.ensureLoaded(user);

    // storeA closes the position first; storeB still has the stale 5-share cache.
    await storeA.submitStockOrder(
      instrument: sellInstrument,
      quantity: 5,
      side: 'sell',
      orderType: 'market',
      marketPrice: 103.70,
      allowShort: false,
    );

    await expectLater(
      () => storeB.submitStockOrder(
        instrument: sellInstrument,
        quantity: 5,
        side: 'sell',
        orderType: 'market',
        marketPrice: 103.70,
        allowShort: false,
      ),
      throwsA(isA<Exception>()),
    );

    final accountDoc = await firestore
        .collection('user')
        .doc(user.uid)
        .collection('paper_account')
        .doc('main')
        .get();
    final ordersSnap = await firestore
        .collection('user')
        .doc(user.uid)
        .collection('paper_orders')
        .get();

    expect(accountDoc.data()?['positions'], isEmpty);
    expect(ordersSnap.docs.length, 2); // 1 buy + 1 sell
    expect(
      accountDoc.data()?['cashBalance'],
      closeTo(100000.0 + (103.70 - 103.50) * 5, 1e-6),
    );
  });

  test('failed close-only sell leaves account and paper_orders untouched',
      () async {
    final firestore = FakeFirebaseFirestore();
    final user = _TestUser();
    final store = PaperTradingStore(
      firestore: firestore,
      isMarketOpen: () => true,
    );
    await store.ensureLoaded(user);

    await expectLater(
      () => store.submitStockOrder(
        instrument: _makeInstrument(symbol: 'PCAR'),
        quantity: 5,
        side: 'sell',
        orderType: 'market',
        marketPrice: 103.70,
        allowShort: false,
      ),
      throwsA(isA<Exception>()),
    );

    final ordersSnap = await firestore
        .collection('user')
        .doc(user.uid)
        .collection('paper_orders')
        .get();
    expect(ordersSnap.docs, isEmpty);
    expect(store.positions, isEmpty);
    expect(store.cashBalance, 100000.0);
  });
}
