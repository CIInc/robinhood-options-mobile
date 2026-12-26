import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/position_analytics_quick_links.dart';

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

class _FakeGenerativeService implements GenerativeService {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  tearDown(() {
    FeatureAccessService.instance.clearOverridesForTesting();
  });

  Widget buildSubject() {
    return MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 320,
          child: PositionAnalyticsQuickLinks(
            brokerageUser:
                BrokerageUser(BrokerageSource.demo, 'demo', null, null),
            service: _FakeBrokerageService(),
            analytics: _FakeAnalytics(),
            observer: _FakeObserver(),
            generativeService: _FakeGenerativeService(),
            user: null,
            userDocRef: null,
            symbols: const ['AAPL', 'SPY', 'AAPL'],
          ),
        ),
      ),
    );
  }

  testWidgets('hides chips when both feature bundles are disabled',
      (tester) async {
    FeatureAccessService.instance.overrideRolloutForTesting(
      FeatureBundle.advancedResearch,
      FeatureRolloutMode.disabled,
    );
    FeatureAccessService.instance.overrideRolloutForTesting(
      FeatureBundle.advancedTrading,
      FeatureRolloutMode.disabled,
    );

    await tester.pumpWidget(buildSubject());
    expect(find.text('Portfolio GEX'), findsNothing);
    expect(find.text('Options Flow'), findsNothing);
  });

  testWidgets('renders both chips cleanly at 320px when enabled',
      (tester) async {
    FeatureAccessService.instance.overrideRolloutForTesting(
      FeatureBundle.advancedResearch,
      FeatureRolloutMode.public,
    );
    FeatureAccessService.instance.overrideRolloutForTesting(
      FeatureBundle.advancedTrading,
      FeatureRolloutMode.public,
    );

    await tester.pumpWidget(buildSubject());
    expect(find.text('Portfolio GEX'), findsOneWidget);
    expect(find.text('Options Flow'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
