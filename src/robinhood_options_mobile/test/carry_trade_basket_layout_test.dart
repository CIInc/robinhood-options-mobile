import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/widgets/carry_trade_optimizer_widget.dart';
import 'firebase_mocks.dart';

void main() {
  testWidgets(
      'CarryTradeOptimizerWidget Basket Builder renders chips and comma formatting at phone width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AgenticTradingProvider>(
        create: (_) =>
            AgenticTradingProvider(analytics: FakeFirebaseAnalytics()),
        child: const MaterialApp(
          home: CarryTradeOptimizerWidget(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to Basket Builder tab.
    await tester.tap(find.text('Basket Builder'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(ChoiceChip, 'Risk-Adjusted'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Max Yield'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Diversified'), findsOneWidget);
    expect(find.text('10,000'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Text &&
            (w.data ?? '').contains('Notional: \$') &&
            (w.data ?? '').contains(','),
      ),
      findsWidgets,
    );
  });

  testWidgets(
      'CarryTradeOptimizerWidget ignores non-finite capital and humanizes Risk Off copy at 320px',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ChangeNotifierProvider<AgenticTradingProvider>(
        create: (_) =>
            AgenticTradingProvider(analytics: FakeFirebaseAnalytics()),
        child: const MaterialApp(
          home: CarryTradeOptimizerWidget(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Basket Builder'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Infinity');
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Text &&
            ((w.data ?? '').contains('Infinity') ||
                (w.data ?? '').contains('NaN') ||
                (w.data ?? '').contains('∞')),
      ),
      findsNothing,
    );

    await tester.tap(find.text('Unwind Risk'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Risk Off'),
      300.0,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('RISK_OFF'), findsNothing);
    expect(find.textContaining('Risk Off'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
