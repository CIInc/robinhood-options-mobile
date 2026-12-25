import 'package:cloud_functions/cloud_functions.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Category for in-app GitHub feedback submissions.
enum FeedbackType {
  bug('bug', 'Bug Report'),
  enhancement('enhancement', 'Feature Request');

  final String label;
  final String displayName;

  const FeedbackType(this.label, this.displayName);
}

/// Sanitized, non-sensitive app/device metadata attached only on explicit
/// user opt-in. Never contains credentials, OAuth tokens, emails, account
/// numbers, positions, orders, or portfolio balances.
class FeedbackDiagnosticMetadata {
  final String appVersion;
  final String buildNumber;
  final String platform;
  final String osVersion;
  final String deviceModel;
  final String themeMode;
  final String locale;

  const FeedbackDiagnosticMetadata({
    required this.appVersion,
    required this.buildNumber,
    required this.platform,
    required this.osVersion,
    required this.deviceModel,
    required this.themeMode,
    required this.locale,
  });

  /// Returns an allowlisted map containing only non-empty sanitized strings.
  Map<String, String> toMap() {
    final raw = <String, String>{
      'appVersion': _sanitize(appVersion),
      'buildNumber': _sanitize(buildNumber),
      'platform': _sanitize(platform),
      'osVersion': _sanitize(osVersion),
      'deviceModel': _sanitize(deviceModel),
      'themeMode': _sanitize(themeMode),
      'locale': _sanitize(locale),
    };
    raw.removeWhere((_, value) => value.isEmpty);
    return raw;
  }

  /// Human-readable ordered pairs for inline privacy preview in the UI.
  List<MapEntry<String, String>> toPreviewEntries() {
    const labels = <String, String>{
      'appVersion': 'App Version',
      'buildNumber': 'Build Number',
      'platform': 'Platform',
      'osVersion': 'OS Version',
      'deviceModel': 'Device Model',
      'themeMode': 'Theme',
      'locale': 'Locale',
    };
    return toMap()
        .entries
        .map((e) => MapEntry(labels[e.key] ?? e.key, e.value))
        .toList();
  }

  static String _sanitize(String value) {
    final cleaned = value
        .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (cleaned.length <= 120) return cleaned;
    return cleaned.substring(0, 120);
  }
}

/// Result returned after creating a GitHub issue via the backend callable.
class GitHubFeedbackResult {
  final int? issueNumber;
  final String issueUrl;
  final String title;
  final FeedbackType type;

  const GitHubFeedbackResult({
    this.issueNumber,
    required this.issueUrl,
    required this.title,
    required this.type,
  });
}

/// Typed exception surfaced to the UI with user-friendly messages and a flag
/// indicating whether opening a pre-filled GitHub URL is recommended.
class GitHubFeedbackException implements Exception {
  final String code;
  final String message;
  final bool suggestFallbackUrl;

  const GitHubFeedbackException({
    required this.code,
    required this.message,
    this.suggestFallbackUrl = true,
  });

  @override
  String toString() => message;
}

typedef FeedbackCallableInvoker = Future<Map<String, dynamic>> Function(
  Map<String, dynamic> payload,
);
typedef FeedbackUrlLauncher = Future<bool> Function(Uri uri);
typedef FeedbackMetadataCollector = Future<FeedbackDiagnosticMetadata>
    Function({
  required String themeMode,
  required String locale,
});

/// Service handling sanitized feedback submission to the `submitGitHubIssue`
/// Firebase Cloud Function, plus graceful fallback to pre-filled GitHub URLs.
class GitHubFeedbackService {
  static const String githubOwner = 'CIInc';
  static const String githubRepo = 'robinhood-options-mobile';
  static const String githubNewIssueBaseUrl =
      'https://github.com/$githubOwner/$githubRepo/issues/new';

  static const int minTitleLength = 4;
  static const int maxTitleLength = 140;
  static const int minDescriptionLength = 10;
  static const int maxDescriptionLength = 4000;

  final FeedbackCallableInvoker? _callableInvoker;
  final FeedbackUrlLauncher? _urlLauncher;
  final FeedbackMetadataCollector? _metadataCollector;

  const GitHubFeedbackService({
    FeedbackCallableInvoker? callableInvoker,
    FeedbackUrlLauncher? urlLauncher,
    FeedbackMetadataCollector? metadataCollector,
  })  : _callableInvoker = callableInvoker,
        _urlLauncher = urlLauncher,
        _metadataCollector = metadataCollector;

  /// Collects strictly non-sensitive device and app metadata.
  Future<FeedbackDiagnosticMetadata> collectMetadata({
    required String themeMode,
    required String locale,
  }) async {
    final collector = _metadataCollector;
    if (collector != null) {
      return collector(themeMode: themeMode, locale: locale);
    }

    String appVersion = 'unknown';
    String buildNumber = 'unknown';
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) appVersion = info.version;
      if (info.buildNumber.isNotEmpty) buildNumber = info.buildNumber;
    } catch (_) {}

    String platform = kIsWeb ? 'Web' : defaultTargetPlatform.name;
    String osVersion = 'unknown';
    String deviceModel = 'unknown';

    try {
      final deviceInfo = DeviceInfoPlugin();
      if (kIsWeb) {
        final web = await deviceInfo.webBrowserInfo;
        platform = 'Web';
        osVersion = web.platform ?? 'web';
        deviceModel = web.browserName.name;
      } else {
        switch (defaultTargetPlatform) {
          case TargetPlatform.iOS:
            final ios = await deviceInfo.iosInfo;
            platform = 'iOS';
            osVersion = ios.systemVersion;
            // Use hardware model identifier (e.g. iPhone16,1), not user's
            // personal device name.
            deviceModel = ios.utsname.machine.isNotEmpty
                ? ios.utsname.machine
                : ios.model;
            break;
          case TargetPlatform.android:
            final android = await deviceInfo.androidInfo;
            platform = 'Android';
            osVersion = android.version.release;
            deviceModel = '${android.manufacturer} ${android.model}'.trim();
            break;
          case TargetPlatform.macOS:
            final mac = await deviceInfo.macOsInfo;
            platform = 'macOS';
            osVersion = mac.osRelease;
            // Use hardware model, not personal computerName.
            deviceModel = mac.model;
            break;
          default:
            break;
        }
      }
    } catch (_) {}

    return FeedbackDiagnosticMetadata(
      appVersion: appVersion,
      buildNumber: buildNumber,
      platform: platform,
      osVersion: osVersion,
      deviceModel: deviceModel,
      themeMode: themeMode,
      locale: locale,
    );
  }

  /// Builds a clean Markdown body matching the server format.
  String buildIssueBody({
    required FeedbackType type,
    required String description,
    required bool includeMetadata,
    FeedbackDiagnosticMetadata? metadata,
  }) {
    final buffer = StringBuffer()
      ..writeln('### ${type.displayName}')
      ..writeln()
      ..writeln(description.trim());

    final entries = includeMetadata && metadata != null
        ? metadata.toPreviewEntries()
        : const <MapEntry<String, String>>[];

    if (entries.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('### Environment (Opt-In Diagnostic Metadata)')
        ..writeln()
        ..writeln('| Field | Value |')
        ..writeln('| --- | --- |');
      for (final entry in entries) {
        buffer.writeln(
          '| ${entry.key} | ${entry.value.replaceAll('|', r'\|')} |',
        );
      }
    }

    buffer
      ..writeln()
      ..writeln('---')
      ..write(
        '_Submitted via RealizeAlpha in-app feedback. '
        'Zero credentials, emails, or account/balance data attached._',
      );

    return buffer.toString();
  }

  /// Builds a pre-filled GitHub new-issue URL for graceful fallback or direct
  /// browser submission.
  Uri buildFallbackIssueUrl({
    required FeedbackType type,
    required String title,
    required String description,
    required bool includeMetadata,
    FeedbackDiagnosticMetadata? metadata,
  }) {
    final trimmedTitle = title.trim();
    final safeTitle = trimmedTitle.length > maxTitleLength
        ? trimmedTitle.substring(0, maxTitleLength)
        : trimmedTitle;
    final body = buildIssueBody(
      type: type,
      description: description,
      includeMetadata: includeMetadata,
      metadata: metadata,
    );
    final safeBody = body.length > 3500 ? '${body.substring(0, 3500)}…' : body;

    return Uri.parse(githubNewIssueBaseUrl).replace(
      queryParameters: {
        'labels': type.label,
        if (safeTitle.isNotEmpty) 'title': safeTitle,
        if (description.trim().isNotEmpty) 'body': safeBody,
      },
    );
  }

  /// Opens the pre-filled GitHub issue URL in an external browser.
  Future<bool> openInGitHub({
    required FeedbackType type,
    required String title,
    required String description,
    required bool includeMetadata,
    FeedbackDiagnosticMetadata? metadata,
  }) async {
    final uri = buildFallbackIssueUrl(
      type: type,
      title: title,
      description: description,
      includeMetadata: includeMetadata,
      metadata: metadata,
    );
    final launcher = _urlLauncher;
    if (launcher != null) {
      return launcher(uri);
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Submits the feedback payload via the `submitGitHubIssue` Cloud Function.
  Future<GitHubFeedbackResult> submitIssue({
    required FeedbackType type,
    required String title,
    required String description,
    required bool includeMetadata,
    FeedbackDiagnosticMetadata? metadata,
  }) async {
    final cleanTitle = title.trim();
    final cleanDescription = description.trim();

    if (cleanTitle.length < minTitleLength ||
        cleanTitle.length > maxTitleLength) {
      throw const GitHubFeedbackException(
        code: 'invalid-argument',
        message:
            'Please enter a title between $minTitleLength and $maxTitleLength characters.',
        suggestFallbackUrl: false,
      );
    }

    if (cleanDescription.length < minDescriptionLength ||
        cleanDescription.length > maxDescriptionLength) {
      throw const GitHubFeedbackException(
        code: 'invalid-argument',
        message:
            'Please enter a description between $minDescriptionLength and $maxDescriptionLength characters.',
        suggestFallbackUrl: false,
      );
    }

    final payload = <String, dynamic>{
      'type': type.label,
      'title': cleanTitle,
      'description': cleanDescription,
      'includeMetadata': includeMetadata,
      if (includeMetadata && metadata != null) 'metadata': metadata.toMap(),
    };

    try {
      Map<String, dynamic> data;
      final invoker = _callableInvoker;
      if (invoker != null) {
        data = await invoker(payload);
      } else {
        final callable =
            FirebaseFunctions.instance.httpsCallable('submitGitHubIssue');
        final response = await callable.call<dynamic>(payload);
        final raw = response.data;
        data = raw is Map
            ? Map<String, dynamic>.from(raw)
            : const <String, dynamic>{};
      }

      final issueUrl = data['issueUrl'] is String
          ? data['issueUrl'] as String
          : 'https://github.com/$githubOwner/$githubRepo/issues';
      final issueNumber = data['issueNumber'] is num
          ? (data['issueNumber'] as num).toInt()
          : null;

      return GitHubFeedbackResult(
        issueNumber: issueNumber,
        issueUrl: issueUrl,
        title: cleanTitle,
        type: type,
      );
    } on FirebaseFunctionsException catch (e) {
      throw _mapFunctionsException(e);
    } on GitHubFeedbackException {
      rethrow;
    } catch (_) {
      throw const GitHubFeedbackException(
        code: 'network',
        message:
            'Could not reach the feedback service. You can open this report directly in GitHub instead.',
        suggestFallbackUrl: true,
      );
    }
  }

  GitHubFeedbackException _mapFunctionsException(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unauthenticated':
        return const GitHubFeedbackException(
          code: 'unauthenticated',
          message:
              'Sign in to submit directly from the app, or open your report directly in GitHub.',
          suggestFallbackUrl: true,
        );
      case 'failed-precondition':
      case 'not-found':
      case 'unavailable':
        return GitHubFeedbackException(
          code: e.code,
          message: e.message?.isNotEmpty == true
              ? e.message!
              : 'Direct GitHub submission is currently unavailable. You can open a pre-filled report in GitHub instead.',
          suggestFallbackUrl: true,
        );
      case 'resource-exhausted':
        return const GitHubFeedbackException(
          code: 'resource-exhausted',
          message:
              'You have reached the hourly submission limit. Please try again later or open your report in GitHub.',
          suggestFallbackUrl: true,
        );
      case 'invalid-argument':
        return GitHubFeedbackException(
          code: 'invalid-argument',
          message: e.message?.isNotEmpty == true
              ? e.message!
              : 'Please check your title and description and try again.',
          suggestFallbackUrl: false,
        );
      default:
        return GitHubFeedbackException(
          code: e.code,
          message:
              'Unable to submit your report right now. You can open it directly in GitHub instead.',
          suggestFallbackUrl: true,
        );
    }
  }
}
