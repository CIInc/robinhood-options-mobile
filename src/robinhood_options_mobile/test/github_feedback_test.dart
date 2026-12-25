import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/services/github_feedback_service.dart';
import 'package:robinhood_options_mobile/widgets/github_feedback_widget.dart';

void main() {
  const sampleMetadata = FeedbackDiagnosticMetadata(
    appVersion: '0.71.11',
    buildNumber: '252',
    platform: 'iOS',
    osVersion: '18.2',
    deviceModel: 'iPhone16,1',
    themeMode: 'dark',
    locale: 'en-US',
  );

  group('GitHubFeedbackService', () {
    test('toMap strips empty fields and sanitizes newlines', () {
      const meta = FeedbackDiagnosticMetadata(
        appVersion: '0.71.11\n',
        buildNumber: '252\t',
        platform: 'iOS',
        osVersion: '',
        deviceModel: 'iPhone   16',
        themeMode: 'light',
        locale: 'en-US',
      );
      final map = meta.toMap();
      expect(map['appVersion'], '0.71.11');
      expect(map['buildNumber'], '252');
      expect(map['deviceModel'], 'iPhone 16');
      expect(map.containsKey('osVersion'), isFalse);
      expect(map.containsKey('email'), isFalse);
      expect(map.containsKey('balance'), isFalse);
    });

    test('buildFallbackIssueUrl encodes labels, title, and opt-in metadata',
        () {
      const service = GitHubFeedbackService();
      final uri = service.buildFallbackIssueUrl(
        type: FeedbackType.bug,
        title: 'Overflow on home card',
        description: 'Occurs on 320px narrow screens.',
        includeMetadata: true,
        metadata: sampleMetadata,
      );
      expect(uri.host, 'github.com');
      expect(uri.path, '/CIInc/robinhood-options-mobile/issues/new');
      expect(uri.queryParameters['labels'], 'bug');
      expect(uri.queryParameters['title'], 'Overflow on home card');
      expect(
        uri.queryParameters['body'],
        contains('| App Version | 0.71.11 |'),
      );
      expect(
        uri.queryParameters['body'],
        contains('Zero credentials, emails, or account/balance data attached.'),
      );
    });

    test('buildFallbackIssueUrl omits metadata when opt-in is false', () {
      const service = GitHubFeedbackService();
      final uri = service.buildFallbackIssueUrl(
        type: FeedbackType.enhancement,
        title: 'Add dark chart theme',
        description: 'Please allow dark chart backgrounds.',
        includeMetadata: false,
        metadata: sampleMetadata,
      );
      expect(uri.queryParameters['labels'], 'enhancement');
      expect(uri.queryParameters['body'], isNot(contains('iPhone16,1')));
    });

    test('submitIssue sends expected payload and parses response', () async {
      Map<String, dynamic>? captured;
      final service = GitHubFeedbackService(
        callableInvoker: (payload) async {
          captured = payload;
          return {
            'issueNumber': 399,
            'issueUrl':
                'https://github.com/CIInc/robinhood-options-mobile/issues/399',
          };
        },
      );

      final result = await service.submitIssue(
        type: FeedbackType.bug,
        title: 'Option chain glitch',
        description: 'The chain briefly flashes old strikes.',
        includeMetadata: true,
        metadata: sampleMetadata,
      );

      expect(result.issueNumber, 399);
      expect(
        result.issueUrl,
        'https://github.com/CIInc/robinhood-options-mobile/issues/399',
      );
      expect(captured?['type'], 'bug');
      expect(captured?['includeMetadata'], isTrue);
      expect((captured?['metadata'] as Map)['appVersion'], '0.71.11');
    });

    test('submitIssue maps failed-precondition and rate-limit errors cleanly',
        () async {
      final unconfigured = GitHubFeedbackService(
        callableInvoker: (_) async {
          throw FirebaseFunctionsException(
            code: 'failed-precondition',
            message: 'GitHub feedback integration is not configured yet.',
          );
        },
      );

      await expectLater(
        () => unconfigured.submitIssue(
          type: FeedbackType.bug,
          title: 'Missing secret test',
          description: 'Detailed description of the issue.',
          includeMetadata: false,
        ),
        throwsA(
          isA<GitHubFeedbackException>()
              .having((e) => e.code, 'code', 'failed-precondition')
              .having((e) => e.suggestFallbackUrl, 'suggestFallbackUrl', true),
        ),
      );

      final rateLimited = GitHubFeedbackService(
        callableInvoker: (_) async {
          throw FirebaseFunctionsException(
            code: 'resource-exhausted',
            message: 'Too many submissions.',
          );
        },
      );

      await expectLater(
        () => rateLimited.submitIssue(
          type: FeedbackType.enhancement,
          title: 'Rate limit test',
          description: 'Detailed description of the feature.',
          includeMetadata: false,
        ),
        throwsA(
          isA<GitHubFeedbackException>()
              .having((e) => e.code, 'code', 'resource-exhausted')
              .having((e) => e.suggestFallbackUrl, 'suggestFallbackUrl', true),
        ),
      );
    });
  });

  group('GithubFeedbackWidget', () {
    testWidgets('defaults metadata toggle to off and shows preview when on',
        (tester) async {
      final service = GitHubFeedbackService(
        metadataCollector: ({required themeMode, required locale}) async =>
            sampleMetadata,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GithubFeedbackWidget(feedbackService: service),
        ),
      );

      final toggle = tester.widget<SwitchListTile>(
        find.byKey(const Key('github_feedback_metadata_toggle')),
      );
      expect(toggle.value, isFalse);
      expect(find.text('Preview of attached metadata'), findsNothing);

      await tester
          .tap(find.byKey(const Key('github_feedback_metadata_toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Preview of attached metadata'), findsOneWidget);
      expect(find.text('0.71.11'), findsOneWidget);
      expect(find.text('iPhone16,1'), findsOneWidget);
      expect(
        find.text(
          'Never includes credentials, OAuth tokens, emails, '
          'account numbers, positions, orders, or balances.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('renders cleanly at 320px width without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final service = GitHubFeedbackService(
        metadataCollector: ({required themeMode, required locale}) async =>
            sampleMetadata,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GithubFeedbackWidget(feedbackService: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('submits successfully and shows confirmation view',
        (tester) async {
      final service = GitHubFeedbackService(
        callableInvoker: (_) async => {
          'issueNumber': 412,
          'issueUrl':
              'https://github.com/CIInc/robinhood-options-mobile/issues/412',
        },
        metadataCollector: ({required themeMode, required locale}) async =>
            sampleMetadata,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GithubFeedbackWidget(
            initialType: FeedbackType.enhancement,
            feedbackService: service,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('github_feedback_title_field')),
        'Add journal export',
      );
      await tester.enterText(
        find.byKey(const Key('github_feedback_description_field')),
        'Allow exporting trade journal entries to CSV.',
      );
      await tester.ensureVisible(
        find.byKey(const Key('github_feedback_submit_button')),
      );
      await tester.tap(find.byKey(const Key('github_feedback_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Thank you for your feedback!'), findsOneWidget);
      expect(find.textContaining('#412'), findsOneWidget);
      expect(find.text('View on GitHub'), findsOneWidget);
    });

    testWidgets('shows error banner with Open in GitHub fallback on failure',
        (tester) async {
      Uri? launchedUri;
      final service = GitHubFeedbackService(
        callableInvoker: (_) async {
          throw FirebaseFunctionsException(
            code: 'failed-precondition',
            message: 'GitHub secret not configured.',
          );
        },
        urlLauncher: (uri) async {
          launchedUri = uri;
          return true;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: GithubFeedbackWidget(feedbackService: service),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('github_feedback_title_field')),
        'Crash on startup',
      );
      await tester.enterText(
        find.byKey(const Key('github_feedback_description_field')),
        'The app crashes immediately after splash screen.',
      );
      await tester.ensureVisible(
        find.byKey(const Key('github_feedback_submit_button')),
      );
      await tester.tap(find.byKey(const Key('github_feedback_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('github_feedback_error_banner')),
        findsOneWidget,
      );
      expect(find.text('GitHub secret not configured.'), findsOneWidget);

      await tester.ensureVisible(find.text('Open in GitHub'));
      await tester.tap(find.text('Open in GitHub'));
      await tester.pumpAndSettle();

      expect(launchedUri, isNotNull);
      expect(launchedUri!.host, 'github.com');
      expect(launchedUri!.queryParameters['labels'], 'bug');
      expect(launchedUri!.queryParameters['title'], 'Crash on startup');
    });
  });
}
