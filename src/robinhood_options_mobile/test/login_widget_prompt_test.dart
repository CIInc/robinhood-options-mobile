import 'dart:convert';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/services/robinhood_service.dart';
import 'package:robinhood_options_mobile/widgets/login_widget.dart';

import 'firebase_mocks.dart';

class _FakeBrokerageUserStore extends BrokerageUserStore {
  _FakeBrokerageUserStore() : super([], 0);

  @override
  Future<void> save() async {}
}

class _FakeRobinhoodService extends RobinhoodService {
  int loginCalls = 0;
  int getChallengeCalls = 0;
  int respondChallengeCalls = 0;
  int postUserViewCalls = 0;

  String challengeStatus = 'issued';
  bool throwOnPostUserView = false;
  bool failSecondLogin = false;

  @override
  Future<http.Response> login(
    Uri authorizationEndpoint,
    String username,
    String password, {
    String? clientId,
    String? secret,
    String? deviceToken,
    String? requestId,
    String? challengeType,
    String? challengeId,
    String? mfaCode,
    String? expiresIn = '86400',
    Iterable<String>? scopes = const ['internal'],
    bool basicAuth = true,
    http.Client? httpClient,
    String? delimiter = ' ',
  }) async {
    loginCalls++;
    if (loginCalls == 1) {
      return http.Response(
        jsonEncode({
          'verification_workflow': {'id': 'wf-123'}
        }),
        200,
      );
    }
    if (failSecondLogin) {
      throw Exception('Network error after resume');
    }
    return http.Response(
      jsonEncode({
        'access_token': 'tok-abc',
        'refresh_token': 'ref-xyz',
        'expires_in': 86400,
        'token_type': 'Bearer',
        'scope': 'internal',
      }),
      200,
      headers: {'content-type': 'application/json'},
    );
  }

  @override
  Future<http.Response> userMachine(String deviceId, String workflowId) async {
    return http.Response(jsonEncode({'id': 'comp-123'}), 200);
  }

  @override
  Future<http.Response> userView(String id) async {
    return http.Response(
      jsonEncode({
        'context': {
          'sheriff_challenge': {
            'id': 'chal-123',
            'type': 'prompt',
          }
        }
      }),
      200,
    );
  }

  @override
  Future<http.Response> getChallenge(String id) async {
    getChallengeCalls++;
    return http.Response(jsonEncode({'status': challengeStatus}), 200);
  }

  @override
  Future<http.Response> respondChallenge(String id, String mfaCode) async {
    respondChallengeCalls++;
    return http.Response(jsonEncode({'error': 'should not be called'}), 400);
  }

  @override
  Future<http.Response> postUserView(String id) async {
    postUserViewCalls++;
    if (throwOnPostUserView) {
      throw Exception('Socket reset');
    }
    return http.Response(jsonEncode({'status': 'ok'}), 200);
  }
}

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  Future<BrokerageUserStore> pumpLogin(
    WidgetTester tester,
    _FakeRobinhoodService service, {
    ValueChanged<BrokerageUser?>? onPopped,
  }) async {
    final analytics = FirebaseAnalytics.instance;
    final store = _FakeBrokerageUserStore();
    await tester.pumpWidget(
      ChangeNotifierProvider<BrokerageUserStore>.value(
        value: store,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  final result = await Navigator.push<BrokerageUser?>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LoginWidget(
                        analytics: analytics,
                        observer:
                            FirebaseAnalyticsObserver(analytics: analytics),
                        initialSource: BrokerageSource.robinhood,
                        initialUserName: 'trader@example.com',
                        robinhoodService: service,
                      ),
                    ),
                  );
                  onPopped?.call(result);
                },
                child: const Text('Open Login'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Login'));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets(
      'tapping Continue after prompt checks getChallenge instead of respondChallenge',
      (tester) async {
    final service = _FakeRobinhoodService();
    BrokerageUser? poppedUser;
    await pumpLogin(tester, service, onPopped: (u) => poppedUser = u);

    // Enter password and tap Login to trigger prompt challenge.
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.ensureVisible(find.text('Login'));
    await tester.tap(find.text('Login'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Continue after prompt'), findsOneWidget);

    // Tapping Continue while still issued should NOT call respondChallenge or hang.
    await tester.ensureVisible(find.text('Continue after prompt'));
    await tester.tap(find.text('Continue after prompt'));
    await tester.pump();

    expect(service.respondChallengeCalls, 0);
    expect(service.getChallengeCalls, greaterThanOrEqualTo(1));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
        find.text(
            'Please approve the login prompt in your Robinhood app first.'),
        findsOneWidget);

    // Approve prompt and tap Continue after prompt -> completes login and pops.
    service.challengeStatus = 'validated';
    await tester.tap(find.text('Continue after prompt'));
    await tester.pumpAndSettle();

    expect(service.respondChallengeCalls, 0);
    expect(service.postUserViewCalls, 1);
    expect(service.loginCalls, 2);
    expect(poppedUser, isNotNull);
    expect(poppedUser!.userName, 'trader@example.com');
  });

  testWidgets('resuming app re-checks prompt challenge and completes login',
      (tester) async {
    final service = _FakeRobinhoodService();
    BrokerageUser? poppedUser;
    await pumpLogin(tester, service, onPopped: (u) => poppedUser = u);

    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.ensureVisible(find.text('Login'));
    await tester.tap(find.text('Login'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Continue after prompt'), findsOneWidget);

    // Simulate switching to Robinhood app, approving, and switching back.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    service.challengeStatus = 'validated';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(service.postUserViewCalls, 1);
    expect(service.loginCalls, 2);
    expect(poppedUser, isNotNull);
  });

  testWidgets(
      'error during postUserView resets loading instead of spinning forever',
      (tester) async {
    final service = _FakeRobinhoodService()..throwOnPostUserView = true;
    await pumpLogin(tester, service);

    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.ensureVisible(find.text('Login'));
    await tester.tap(find.text('Login'));
    await tester.pump();
    await tester.pump();

    service.challengeStatus = 'validated';
    await tester.tap(find.text('Continue after prompt'));
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Continue after prompt'), findsOneWidget);
    expect(find.text('Verification failed. Please try again.'), findsOneWidget);
  });
}
