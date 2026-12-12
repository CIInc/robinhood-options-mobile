import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/widgets/login_widget.dart';

import 'firebase_mocks.dart';

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  testWidgets(
      'login carousel adds an invisible end spacer so final option stays swipe-reachable',
      (tester) async {
    final analytics = FirebaseAnalytics.instance;

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BrokerageUserStore([], 0),
        child: MaterialApp(
          home: LoginWidget(
            analytics: analytics,
            observer: FirebaseAnalyticsObserver(analytics: analytics),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final carousel = tester.widget<CarouselView>(find.byType(CarouselView));
    expect(carousel.children, hasLength(7));
    await tester.drag(find.byType(CarouselView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Fidelity'), findsOneWidget);
  });

  testWidgets('login auto-selects initialSource and pre-fills initialUserName',
      (tester) async {
    final analytics = FirebaseAnalytics.instance;

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BrokerageUserStore([], 0),
        child: MaterialApp(
          home: LoginWidget(
            analytics: analytics,
            observer: FirebaseAnalyticsObserver(analytics: analytics),
            initialSource: BrokerageSource.robinhood,
            initialUserName: 'test_trader',
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Robinhood Login'), findsOneWidget);
    expect(find.text('test_trader'), findsOneWidget);
  });
}
