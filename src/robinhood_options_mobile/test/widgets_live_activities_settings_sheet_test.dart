import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';
import 'package:robinhood_options_mobile/widgets/widgets_live_activities_settings_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const homeWidgetChannel = MethodChannel('home_widget');
  final Map<String, dynamic> stored = {};

  setUp(() {
    stored.clear();
    LiveActivityService.instance.clearInternalState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(homeWidgetChannel, (call) async {
      switch (call.method) {
        case 'getWidgetData':
          final args = call.arguments as Map<dynamic, dynamic>;
          return stored[args['id'] as String];
        case 'saveWidgetData':
          final args = call.arguments as Map<dynamic, dynamic>;
          stored[args['id'] as String] = args['data'];
          return true;
        case 'updateWidget':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    LiveActivityService.instance.clearInternalState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(homeWidgetChannel, null);
  });

  testWidgets('renders privacy mode, snooze, active sessions at 320px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    stored['trailing_stop_snooze_until_ms'] =
        DateTime.now().add(const Duration(minutes: 15)).millisecondsSinceEpoch;

    await LiveActivityService.instance.startPendingApprovalActivity(
      proposalId: 'p1',
      symbol: 'AAPL',
      actionLabel: 'BUY 1',
      currentPrice: 210.0,
      estimatedValue: 210.0,
      expiresAt: DateTime.now().add(const Duration(minutes: 20)),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WidgetsLiveActivitiesSettingsSheet(showBalances: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Widgets & Live Activities'), findsOneWidget);
    expect(find.textContaining('Hidden (%-Only)'), findsOneWidget);
    expect(find.text('Trailing-stop alerts snoozed'), findsOneWidget);
    expect(find.text('Active Live Activities (1)'), findsOneWidget);
    expect(find.textContaining('AAPL · Approval'), findsOneWidget);

    await tester.tap(find.text('Clear Snooze'));
    await tester.pumpAndSettle();
    expect(stored['trailing_stop_snooze_until_ms'], 0.0);

    await tester.tap(find.text('End All'));
    await tester.pumpAndSettle();
    expect(find.text('Active Live Activities (0)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
