import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/widgets/investor_groups_widget.dart';

import 'firebase_mocks.dart';

class FakeObserver extends Fake implements FirebaseAnalyticsObserver {}

class FakeAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logScreenView({
    String? screenClass,
    String? screenName,
    AnalyticsCallOptions? callOptions,
    Map<String, Object>? parameters,
  }) async {}

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class MockFirebaseUser extends Fake implements firebase_auth.User {
  @override
  String get uid => 'test_user_id';
  @override
  String? get displayName => 'Test User';
  @override
  String? get photoURL => null;
}

class MockAgenticTradingProvider extends ChangeNotifier
    implements AgenticTradingProvider {
  @override
  AgenticTradingConfig config = AgenticTradingConfig(
    strategyConfig: TradeStrategyConfig(),
    autoTradeEnabled: false,
  );

  @override
  bool showAutoTradingVisual = false;

  @override
  bool emergencyStopActivated = false;

  @override
  int dailyTradeCount = 0;

  @override
  int autoTradeCountdownSeconds = 300;

  @override
  List<Map<String, dynamic>> pendingOrders = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  group('InvestorGroupsWidget Streamlined Redesign Tests', () {
    late FakeFirebaseFirestore fakeDb;
    late FirestoreService firestoreService;
    final fakeAnalytics = FakeAnalytics();
    final fakeObserver = FakeObserver();
    final brokerageUser =
        BrokerageUser(BrokerageSource.demo, 'demo_user', null, null);
    final service = DemoService();
    late MockAgenticTradingProvider mockAgenticProvider;
    late BrokerageUserStore mockBrokerageUserStore;
    late AccountStore mockAccountStore;

    setUp(() {
      FeatureAccessService.instance.overrideRolloutForTesting(
          FeatureBundle.socialCopy, FeatureRolloutMode.public);
      fakeDb = FakeFirebaseFirestore();
      firestoreService = FirestoreService(firestore: fakeDb);
      mockAgenticProvider = MockAgenticTradingProvider();
      mockBrokerageUserStore = BrokerageUserStore([], 0);
      mockAccountStore = AccountStore();
    });

    tearDown(() {
      FeatureAccessService.instance.clearOverridesForTesting();
    });

    Widget createTestWidget() {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<AgenticTradingProvider>.value(
            value: mockAgenticProvider,
          ),
          ChangeNotifierProvider<BrokerageUserStore>.value(
            value: mockBrokerageUserStore,
          ),
          ChangeNotifierProvider<AccountStore>.value(
            value: mockAccountStore,
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: InvestorGroupsWidget(
            firestoreService: firestoreService,
            brokerageUser: brokerageUser,
            service: service,
            analytics: fakeAnalytics,
            observer: fakeObserver,
          ),
        ),
      );
    }

    testWidgets(
        'renders 4 primary tabs (Feed, Leaderboard, Groups, Traders) and direct action buttons when logged in',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      FakeFirebaseAuth.mockUser = MockFirebaseUser();
      addTearDown(() {
        FakeFirebaseAuth.mockUser = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Verify the 4 primary tabs
      expect(find.text('Feed'), findsOneWidget);
      expect(find.text('Leaderboard'), findsOneWidget);
      expect(find.text('Groups'), findsOneWidget);
      expect(find.text('Traders'), findsOneWidget);

      // Verify overflow action menu button is removed from app bar
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);

      // Verify direct action button is present in app bar and Find Traders is removed from app bar
      expect(find.byTooltip('Copy Trading History'), findsOneWidget);
      expect(find.byTooltip('Find Traders'), findsNothing);
    });

    testWidgets(
        'hides app bar direct action buttons when user is not logged in',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Verify overflow menu and direct buttons are NOT present in app bar
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
      expect(find.byTooltip('Copy Trading History'), findsNothing);
      expect(find.byTooltip('Find Traders'), findsNothing);
    });

    testWidgets('tapping Groups tab displays segmented filter chips',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Tap the 'Groups' tab (index 2)
      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();

      // Verify segmented filter chips are present
      expect(find.text('All Groups'), findsOneWidget);
      expect(find.text('My Groups'), findsOneWidget);
      expect(find.text('Invitations'), findsOneWidget);

      // Verify old confusing discover cards are gone
      expect(find.text('Ranked traders & returns'), findsNothing);
      expect(find.text('Find & follow top peers'), findsNothing);
    });

    testWidgets(
        'Groups tab renders toolbar with category chips, search bar, and sort menu icon',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();

      // Verify Search bar and sort button
      expect(find.byType(CupertinoSearchTextField), findsOneWidget);
      expect(find.byIcon(Icons.sort_rounded), findsOneWidget);

      // Verify Category chips are present
      expect(find.text('All Groups'), findsOneWidget);
      expect(find.text('My Groups'), findsOneWidget);
      expect(find.text('Invitations'), findsOneWidget);

      // Verify redundant sort chips are removed
      expect(find.widgetWithText(ChoiceChip, 'Members'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Recent'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Name'), findsNothing);

      // Verify Search is located below the Category chips row
      final chipPos = tester.getTopLeft(find.text('All Groups'));
      final searchPos =
          tester.getTopLeft(find.byType(CupertinoSearchTextField));
      expect(searchPos.dy, greaterThan(chipPos.dy));

      // Verify sort popup menu button opens options
      await tester.tap(find.byIcon(Icons.sort_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Most Members'), findsOneWidget);
      expect(find.text('Recent Activity'), findsOneWidget);
      expect(find.text('Alphabetical'), findsOneWidget);
    });

    testWidgets(
        'Leaderboard tab renders Publish floating action button matching other tabs',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      FakeFirebaseAuth.mockUser = MockFirebaseUser();
      addTearDown(() {
        FakeFirebaseAuth.mockUser = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // On Tab 0 (Feed), Share Idea FAB is present
      expect(find.text('Share Idea'), findsOneWidget);
      expect(find.text('Publish'), findsNothing);

      // Switch to Tab 1 (Leaderboard)
      await tester.tap(find.text('Leaderboard'));
      await tester.pumpAndSettle();

      // Publish FAB is now present to match other tabs
      expect(find.text('Publish'), findsOneWidget);
      expect(find.text('Share Idea'), findsNothing);
      expect(find.text('Create Group'), findsNothing);

      // Tapping Publish opens PublishPortfolioBottomSheet
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(find.text('Leaderboard Publication'), findsOneWidget);
    });

    testWidgets('tapping Traders tab switches to Discover Traders view',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      FakeFirebaseAuth.mockUser = MockFirebaseUser();
      addTearDown(() {
        FakeFirebaseAuth.mockUser = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Tap Traders tab
      await tester.tap(find.text('Traders'));
      await tester.pumpAndSettle();

      // Traders search bar is now visible
      expect(find.byType(CupertinoSearchTextField), findsOneWidget);
      expect(find.text('Search traders by name'), findsOneWidget);
    });

    testWidgets(
        'Groups tab displays mock public groups, my groups, and invitations for demo account',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget());
      await tester.pumpAndSettle();

      // Tap Groups tab (index 2)
      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();

      // All Groups (public) should show mock public groups
      expect(find.text('Tech Momentum Alpha'), findsOneWidget);
      expect(find.text('Theta Decay Syndicate'), findsOneWidget);
      expect(find.text('Macro Trend Riders'), findsOneWidget);

      // Switch to My Groups
      await tester.tap(find.text('My Groups'));
      await tester.pumpAndSettle();

      expect(find.text('Tech Momentum Alpha'), findsOneWidget);
      expect(find.text('Demo Alpha Fund'), findsOneWidget);

      // Switch to Invitations
      await tester.tap(find.text('Invitations'));
      await tester.pumpAndSettle();

      expect(find.text('Theta Decay Syndicate'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);
    });
  });
}
