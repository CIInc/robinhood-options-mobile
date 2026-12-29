import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/widgets/shared/reset_paper_account_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildHost(PaperTradingStore store, {ValueChanged<bool>? onResult}) {
    return ChangeNotifierProvider<PaperTradingStore>.value(
      value: store,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                final result = await showResetPaperAccountDialog(context);
                onResult?.call(result);
              },
              child: const Text('Open Reset Dialog'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('cancel does not reset paper account', (tester) async {
    final store = PaperTradingStore(
      firestore: FakeFirebaseFirestore(),
      isMarketOpen: () => true,
    );
    await store.resetAccount(initialCapital: 42000.0);

    bool? result;
    await tester.pumpWidget(buildHost(store, onResult: (v) => result = v));
    await tester.tap(find.text('Open Reset Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Reset paper account?'), findsOneWidget);
    expect(find.text('42,000'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
    expect(store.initialCapital, 42000.0);
    expect(store.cashBalance, 42000.0);
  });

  testWidgets('validates positive starting capital and accepts preset',
      (tester) async {
    final store = PaperTradingStore(
      firestore: FakeFirebaseFirestore(),
      isMarketOpen: () => true,
    );
    await store.resetAccount(initialCapital: 100000.0);

    bool? result;
    await tester.pumpWidget(buildHost(store, onResult: (v) => result = v));
    await tester.tap(find.text('Open Reset Dialog'));
    await tester.pumpAndSettle();

    // Enter zero -> validation error
    await tester.enterText(
      find.byKey(const ValueKey('resetPaperCapitalInput')),
      '0',
    );
    await tester
        .tap(find.byKey(const ValueKey('confirmResetPaperAccountButton')));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a positive starting capital amount.'),
      findsOneWidget,
    );
    expect(store.cashBalance, 100000.0);

    // Tap $50k preset and confirm
    await tester.tap(find.byKey(const ValueKey('resetPaperPreset_50000')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('confirmResetPaperAccountButton')));
    await tester.pumpAndSettle();

    expect(result, isTrue);
    expect(store.initialCapital, 50000.0);
    expect(store.cashBalance, 50000.0);
    expect(find.text('Paper account reset to \$50,000.'), findsOneWidget);
  });

  testWidgets('confirm with custom amount resets account', (tester) async {
    final store = PaperTradingStore(
      firestore: FakeFirebaseFirestore(),
      isMarketOpen: () => true,
    );
    await store.resetAccount(initialCapital: 100000.0);

    await tester.pumpWidget(buildHost(store));
    await tester.tap(find.text('Open Reset Dialog'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('resetPaperCapitalInput')),
      '75000',
    );
    await tester
        .tap(find.byKey(const ValueKey('confirmResetPaperAccountButton')));
    await tester.pumpAndSettle();

    expect(store.initialCapital, 75000.0);
    expect(store.cashBalance, 75000.0);
  });
}
