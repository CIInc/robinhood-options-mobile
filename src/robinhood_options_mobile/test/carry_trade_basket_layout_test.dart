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
}
